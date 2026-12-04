import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../books/books_card.dart';
import '../cycles/cycle_button.dart';
import '../cycles/start_cycle.dart';
import '../entries/entry_list.dart';
import '../entries/new_entry.dart';

/// Which calendar month Records shows when there are no cycles yet.
/// A Notifier is Riverpod's way to hold a value plus the methods allowed to
/// change it.
class SelectedMonth extends Notifier<DateTime> {
  @override
  DateTime build() => startOfMonth(DateTime.now());

  void previous() => state = addMonths(state, -1);
  void next() => state = addMonths(state, 1);
}

final selectedMonthProvider = NotifierProvider<SelectedMonth, DateTime>(SelectedMonth.new);

/// Which cycle Records shows, by index into the period list.
/// Null means "the newest one", so starting a new cycle jumps to it.
class SelectedCycle extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? index) => state = index;
}

final selectedCycleProvider = NotifierProvider<SelectedCycle, int?>(SelectedCycle.new);

class RecordsScreen extends ConsumerWidget {
  const RecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cycles = ref.watch(cyclesProvider).value;
    final earliest = ref.watch(earliestEntryProvider).value;
    // Archived accounts can't take new records, so they don't count.
    final hasAccounts = ref.watch(accountsProvider).value?.any((a) => !a.account.archived) ?? true;

    // Decide what period to show and how to step to its neighbours.
    final PeriodInfo current;
    VoidCallback? onPrevious, onNext;
    PeriodInfo? unbalancedPrevious;
    final bool usingCycles = cycles != null && cycles.isNotEmpty;

    if (usingCycles) {
      final periods = cyclePeriods(cycles, earliestEntry: earliest);
      final pick = ref.watch(selectedCycleProvider);
      final i = (pick == null || pick >= periods.length) ? periods.length - 1 : pick;
      current = periods[i];
      final sel = ref.read(selectedCycleProvider.notifier);
      // Viewing now (the running cycle, or the time since the last one
      // ended) and the latest ended cycle hasn't been balanced?
      if (current.isOpenCycle || current.isAfterLastCycle) {
        final ended = periods.take(i).lastWhere((p) => p.cycle?.endAt != null, orElse: () => current);
        if (ended != current && ended.cycle!.reconciledAt == null) unbalancedPrevious = ended;
      }
      if (i > 0) onPrevious = () => sel.select(i - 1);
      if (i < periods.length - 1) onNext = () => sel.select(i + 1 == periods.length - 1 ? null : i + 1);
    } else {
      final month = ref.watch(selectedMonthProvider);
      current = PeriodInfo(period: monthPeriod(month), label: fmtMonth(month), detail: '');
      onPrevious = ref.read(selectedMonthProvider.notifier).previous;
      onNext = ref.read(selectedMonthProvider.notifier).next;
    }

    final entries = ref.watch(periodEntriesProvider(current.period));

    Future<void> startCycle() async {
      if (await showStartCycleDialog(context, ref)) ref.read(selectedCycleProvider.notifier).select(null);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Records'), actions: const [CycleButton()]),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-records', // tabs stay alive, so each FAB needs its own tag
        tooltip: 'Add entry',
        onPressed: () => openNewEntry(context, ref),
        child: const Icon(Icons.add),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _PeriodHeader(
              info: current,
              unit: usingCycles ? 'cycle' : 'month',
              totals: entries.value == null ? null : PeriodTotals.of(entries.value!),
              onPrevious: onPrevious,
              onNext: onNext,
              onStartCycle: current.isOpenCycle || current.isAfterLastCycle ? startCycle : null,
            ),
          ),
          if (cycles != null && !usingCycles && hasAccounts)
            SliverToBoxAdapter(child: _CycleIntro(onStart: startCycle)),
          if (unbalancedPrevious != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.balance),
                    title: Text('Balance the books for ${unbalancedPrevious.label}?'),
                    subtitle: const Text('Check each account’s real balance at the end of last cycle.'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/balance?cycle=${unbalancedPrevious!.cycle!.id}'),
                  ),
                ),
              ),
            ),
          if (hasAccounts) SliverToBoxAdapter(child: BooksCard(key: ValueKey(current.period), info: current)),
          ...entries.when(
            loading: () => [const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))],
            error: (e, _) => [SliverToBoxAdapter(child: Text('$e'))],
            data: (list) => [
              if (list.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyHint(
                    icon: Icons.receipt_long_outlined,
                    text: !hasAccounts
                        ? 'Start by adding your accounts: tap + to add your first one.'
                        : current.isOpenCycle
                            ? 'Nothing in this cycle yet. Tap + to add income, an expense or a transfer.'
                            : current.isAfterLastCycle
                                ? 'No cycle is running. Entries still show here; start a cycle when your salary lands.'
                                : 'Nothing recorded in ${current.label}.',
                  ),
                )
              else
                EntryListSliver(entries: list),
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          ),
        ],
      ),
    );
  }
}

class _PeriodHeader extends StatelessWidget {
  const _PeriodHeader({
    required this.info,
    required this.unit,
    required this.totals,
    this.onPrevious,
    this.onNext,
    this.onStartCycle,
  });

  final PeriodInfo info;
  final String unit;
  final PeriodTotals? totals;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  /// Only set while viewing the running cycle.
  final VoidCallback? onStartCycle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final money = context.money;
    final tt = totals;
    Widget figure(String name, int? v, Color color, {bool signed = false}) => Expanded(
          child: Column(
            children: [
              Text(name, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              FittedBox(
                child: Text(v == null ? '—' : Money.format(v, signed: signed),
                    style: t.textTheme.titleSmall?.copyWith(color: color)),
              ),
            ],
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(tooltip: 'Previous $unit', onPressed: onPrevious, icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: Column(
                  children: [
                    Text(info.label, textAlign: TextAlign.center, style: t.textTheme.titleMedium),
                    if (info.detail.isNotEmpty)
                      Text(info.detail,
                          textAlign: TextAlign.center,
                          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                    if (onStartCycle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: FilledButton.tonalIcon(
                          onPressed: onStartCycle,
                          icon: const Icon(Icons.restart_alt, size: 18),
                          label: const Text('Start new cycle'),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(tooltip: 'Next $unit', onPressed: onNext, icon: const Icon(Icons.chevron_right)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              figure('EXPENSE', tt?.expense, money.expense),
              figure('INCOME', tt?.income, money.income),
              figure('TOTAL', tt?.net, (tt?.net ?? 0) < 0 ? money.expense : money.income, signed: true),
            ],
          ),
          const Divider(height: 24),
        ],
      ),
    );
  }
}

/// Shown until the first cycle is started.
class _CycleIntro extends StatelessWidget {
  const _CycleIntro({required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        color: t.colorScheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Track by pay cycle', style: t.textTheme.titleSmall),
              const SizedBox(height: 4),
              const Text('Start a cycle whenever your salary lands. Everything from that moment counts in it, '
                  'until you start the next one.'),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(onPressed: onStart, icon: const Icon(Icons.play_arrow), label: const Text('Start a cycle')),
            ],
          ),
        ),
      ),
    );
  }
}
