import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/chart_colors.dart';
import '../../core/icons.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/analysis.dart';
import '../../data/db/app_database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../cycles/cycle_button.dart';
import '../period/period_nav.dart';
import 'trend_chart.dart';

/// Which breakdown is showing: spending or income.
class _BreakdownKind extends Notifier<EntryKind> {
  @override
  EntryKind build() => EntryKind.expense;
  void set(EntryKind k) => state = k;
}

final _breakdownKindProvider = NotifierProvider<_BreakdownKind, EntryKind>(_BreakdownKind.new);

class AnalysisScreen extends ConsumerWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nav = ref.watch(periodNavProvider);
    if (nav == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final entries = ref.watch(periodEntriesProvider(nav.current.period)).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Analysis'), actions: const [CycleButton()]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          PeriodSwitcher(nav: nav),
          const SizedBox(height: 8),
          if (entries == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else ...[
            _VerdictCard(verdictOf(entries), unit: nav.unit),
            if (nav.recent.length >= 2) ...[const SizedBox(height: 12), _TrendCard(nav: nav)],
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.event_note_outlined),
                title: Text('Plan the next ${nav.unit}'),
                subtitle: const Text('Will your money last? See it before it happens.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/analysis/plan'),
              ),
            ),
            const SizedBox(height: 12),
            _BreakdownCard(entries: entries),
          ],
        ],
      ),
    );
  }
}

/// The headline: are you gaining or losing this period?
class _VerdictCard extends StatelessWidget {
  const _VerdictCard(this.v, {required this.unit});
  final Verdict v;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final money = context.money;
    final onCard = c.onPrimaryContainer;
    final rate = v.keptRate;

    final sentences = <String>[
      if (v.isEmpty) 'Nothing recorded this $unit yet.',
      if (!v.isEmpty) 'You brought in ${Money.format(v.income)} and spent ${Money.format(v.spent)}.',
      if (v.investmentChange != 0)
        'Your investments ${v.investmentChange > 0 ? 'went up' : 'went down'} ${Money.format(v.investmentChange.abs())} '
            '(not counted above: market moves aren’t income or spending).',
      if (v.adjustmentsNet != 0)
        'Balance checks found ${Money.format(v.adjustmentsNet.abs())} ${v.adjustmentsNet < 0 ? 'of unrecorded spending' : 'more than recorded'}.',
      if (v.savedNet > 0) '${Money.format(v.savedNet)} went into savings and investments.',
      if (v.savedNet < 0) 'You took ${Money.format(-v.savedNet)} out of savings and investments.',
    ];

    return Card(
      color: c.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!v.isEmpty)
              // Icon + words, never colour alone, so it reads for everyone.
              Chip(
                avatar: Icon(v.gaining ? Icons.trending_up : Icons.trending_down,
                    color: v.gaining ? money.income : money.expense),
                label: Text(v.gaining ? 'You are gaining' : 'You are losing'),
                backgroundColor: c.surface,
                side: BorderSide.none,
              ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                Money.format(v.net, signed: true),
                style: t.textTheme.displaySmall?.copyWith(color: onCard, fontWeight: FontWeight.w300),
              ),
            ),
            Text('kept this $unit', style: t.textTheme.labelMedium?.copyWith(color: onCard)),
            const SizedBox(height: 12),
            Text(sentences.join(' '), style: t.textTheme.bodyMedium?.copyWith(color: onCard)),
            if (rate != null) ...[
              const SizedBox(height: 12),
              Text('You kept ${(rate * 100).round()}% of your income.',
                  style: t.textTheme.labelLarge?.copyWith(color: onCard)),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrendCard extends ConsumerWidget {
  const _TrendCard({required this.nav});
  final PeriodNav nav;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    // One live query per period shown; Riverpod shares them with any other
    // screen watching the same period.
    final groups = <TrendGroup>[
      for (final p in nav.recent)
        () {
          final v = verdictOf(ref.watch(periodEntriesProvider(p.period)).value ?? const []);
          return TrendGroup(label: shortLabelOf(p), income: v.income, spent: v.spent);
        }(),
    ];
    final sel = groups.last;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Income vs spending, last ${groups.length} ${nav.unit}s', style: t.textTheme.titleSmall),
            const SizedBox(height: 6),
            const Wrap(spacing: 16, children: [
              LegendItem(color: chartIncome, label: 'Income'),
              LegendItem(color: chartSpent, label: 'Spending'),
            ]),
            const SizedBox(height: 12),
            TrendChart(groups: groups, selected: groups.length - 1, onSelect: nav.selectRecent),
            const SizedBox(height: 8),
            Text(
              '${nav.current.label}: in ${Money.format(sel.income)} · spent ${Money.format(sel.spent)}. '
              'Tap a ${nav.unit} to view it.',
              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// Categories ranked largest first: one bar per category, one colour.
/// (A donut is hard to read with many close values; bars on one baseline
/// compare much more exactly.)
class _BreakdownCard extends ConsumerWidget {
  const _BreakdownCard({required this.entries});
  final List<EntryView> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final kind = ref.watch(_breakdownKindProvider);
    final ranked = rankCategories(entries, kind);
    final total = ranked.fold(0, (s, r) => s + r.amount);
    final top = ranked.isEmpty ? 1 : ranked.first.amount;
    final barColor = kind == EntryKind.expense ? chartSpent : chartIncome;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<EntryKind>(
              segments: const [
                ButtonSegment(value: EntryKind.expense, label: Text('Spending')),
                ButtonSegment(value: EntryKind.income, label: Text('Income')),
              ],
              selected: {kind},
              onSelectionChanged: (s) => ref.read(_breakdownKindProvider.notifier).set(s.first),
            ),
            const SizedBox(height: 12),
            if (ranked.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(kind == EntryKind.expense ? 'No spending recorded.' : 'No income recorded.',
                    textAlign: TextAlign.center, style: TextStyle(color: t.colorScheme.onSurfaceVariant)),
              )
            else ...[
              Text('${kind == EntryKind.expense ? 'Spent' : 'Received'} ${Money.format(total)} in ${ranked.length} '
                  '${ranked.length == 1 ? 'category' : 'categories'}', style: t.textTheme.titleSmall),
              const SizedBox(height: 8),
              for (final r in ranked) _RankedRow(r, share: r.amount / total, fill: r.amount / top, color: barColor),
            ],
          ],
        ),
      ),
    );
  }
}

class _RankedRow extends StatelessWidget {
  const _RankedRow(this.r, {required this.share, required this.fill, required this.color});
  final CategoryTotal r;
  final double share, fill;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = r.category;
    final pct = (share * 100).toStringAsFixed(share < .1 ? 1 : 0);
    return Semantics(
      label: '${c?.name ?? 'Uncategorised'}: ${Money.format(r.amount)}, $pct percent',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Color(c?.colorValue ?? 0xFF78716C),
              foregroundColor: Colors.white,
              child: Icon(iconFor(c?.iconKey ?? ''), size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(c?.name ?? 'Uncategorised', overflow: TextOverflow.ellipsis)),
                      Text(Money.format(r.amount), style: t.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        // Thin bar, one hue, scaled to the largest category.
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: fill,
                            minHeight: 8,
                            color: color,
                            backgroundColor: t.colorScheme.surfaceContainerHighest,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 52,
                        child: Text('$pct%', textAlign: TextAlign.right, style: t.textTheme.bodySmall),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
