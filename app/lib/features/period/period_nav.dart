import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../../data/providers.dart';

/// Which calendar month is shown when there are no cycles yet.
/// A Notifier is Riverpod's way to hold a value plus the methods allowed to
/// change it.
class SelectedMonth extends Notifier<DateTime> {
  @override
  DateTime build() => startOfMonth(DateTime.now());

  void previous() => state = addMonths(state, -1);
  void next() => state = addMonths(state, 1);
  void set(DateTime month) => state = startOfMonth(month);
}

final selectedMonthProvider = NotifierProvider<SelectedMonth, DateTime>(SelectedMonth.new);

/// Which cycle is shown, by index into the period list.
/// Null means "the newest one", so starting a new cycle jumps to it.
class SelectedCycle extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? index) => state = index;
}

final selectedCycleProvider = NotifierProvider<SelectedCycle, int?>(SelectedCycle.new);

/// The period on screen, its neighbours and how to step between them.
/// Records, Analysis and Budgets all read this, so they stay on the same
/// period as you switch tabs.
class PeriodNav {
  const PeriodNav({
    required this.current,
    required this.usingCycles,
    required this.recent,
    this.previous,
    this.budgetSource,
    this.onPrevious,
    this.onNext,
    required this.selectRecent,
  });

  final PeriodInfo current;
  final PeriodInfo? previous;

  /// Where "Copy limits" copies from: the previous month, or the nearest
  /// earlier *cycle*. Gaps and "before your first cycle" are skipped; they
  /// almost never have budgets of their own.
  final PeriodInfo? budgetSource;
  final bool usingCycles;

  /// Up to six periods ending with [current], oldest first (for trends).
  final List<PeriodInfo> recent;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  /// Jumps to `recent[i]` (e.g. tapping a bar in a trend chart).
  final void Function(int i) selectRecent;

  String get unit => usingCycles ? 'cycle' : 'month';
}

PeriodInfo _monthInfo(DateTime m) => PeriodInfo(period: monthPeriod(m), label: fmtMonth(m), detail: '');

/// Null while cycles are still loading.
final periodNavProvider = Provider<PeriodNav?>((ref) {
  final cycles = ref.watch(cyclesProvider).value;
  if (cycles == null) return null;
  final earliest = ref.watch(earliestEntryProvider).value;

  if (cycles.isEmpty) {
    final month = ref.watch(selectedMonthProvider);
    final sel = ref.read(selectedMonthProvider.notifier);
    return PeriodNav(
      selectRecent: (i) => sel.set(addMonths(month, i - 5)),
      current: _monthInfo(month),
      previous: _monthInfo(addMonths(month, -1)),
      budgetSource: _monthInfo(addMonths(month, -1)),
      usingCycles: false,
      recent: [for (var i = 5; i >= 0; i--) _monthInfo(addMonths(month, -i))],
      onPrevious: sel.previous,
      onNext: sel.next,
    );
  }

  final periods = cyclePeriods(cycles, earliestEntry: earliest);
  final pick = ref.watch(selectedCycleProvider);
  final i = (pick == null || pick >= periods.length) ? periods.length - 1 : pick;
  final sel = ref.read(selectedCycleProvider.notifier);
  final first = max(0, i - 5);
  return PeriodNav(
    selectRecent: (k) => sel.select(first + k == periods.length - 1 ? null : first + k),
    current: periods[i],
    previous: i > 0 ? periods[i - 1] : null,
    budgetSource: periods.sublist(0, i).reversed.where((p) => p.cycle != null).firstOrNull,
    usingCycles: true,
    recent: periods.sublist(first, i + 1),
    onPrevious: i > 0 ? () => sel.select(i - 1) : null,
    // Stepping onto the newest period stores null, so it stays "newest".
    onNext: i < periods.length - 1 ? () => sel.select(i + 1 == periods.length - 1 ? null : i + 1) : null,
  );
});

/// A few characters for chart axes: "Nov 25" for a cycle, "Nov" for a month.
String shortLabelOf(PeriodInfo p) {
  if (p.cycle != null) return DateFormat('MMM d').format(p.cycle!.startAt);
  final start = p.period.start;
  if (start == null) return 'Before';
  if (p.isGap) return 'Gap';
  return DateFormat('MMM').format(start);
}

/// Budgets are stored against this key (see the Budgets table).
String budgetKeyOf(PeriodInfo p) {
  if (p.cycle != null) return 'cycle:${p.cycle!.id}';
  final start = p.period.start;
  if (start == null) return 'before';
  // A gap between cycles has no id; it is known by when it began.
  if (p.isGap) return 'gap:${start.millisecondsSinceEpoch}';
  return 'month:${start.year}-${start.month.toString().padLeft(2, '0')}';
}

/// ‹ label/detail › with previous/next buttons.
class PeriodSwitcher extends StatelessWidget {
  const PeriodSwitcher({super.key, required this.nav, this.below});
  final PeriodNav nav;

  /// Extra widget under the label (Records puts "Start new cycle" here).
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final info = nav.current;
    return Row(
      children: [
        IconButton(tooltip: 'Previous ${nav.unit}', onPressed: nav.onPrevious, icon: const Icon(Icons.chevron_left)),
        Expanded(
          child: Column(
            children: [
              Text(info.label, textAlign: TextAlign.center, style: t.textTheme.titleMedium),
              if (info.detail.isNotEmpty)
                Text(info.detail,
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ?below,
            ],
          ),
        ),
        IconButton(tooltip: 'Next ${nav.unit}', onPressed: nav.onNext, icon: const Icon(Icons.chevron_right)),
      ],
    );
  }
}
