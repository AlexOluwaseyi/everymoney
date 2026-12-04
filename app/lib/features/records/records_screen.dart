import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../books/books_card.dart';
import '../cycles/start_cycle.dart';
import '../entries/entry_list.dart';
import '../period/period_nav.dart';

class RecordsScreen extends ConsumerWidget {
  const RecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nav = ref.watch(periodNavProvider);
    final hasAccounts = ref.watch(accountsProvider).value?.isNotEmpty ?? true;
    if (nav == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final current = nav.current;

    // Viewing the running cycle and the one before hasn't been balanced?
    final prev = nav.previous;
    final unbalancedPrevious =
        current.isOpenCycle && prev?.cycle != null && prev!.cycle!.reconciledAt == null ? prev : null;

    final entries = ref.watch(periodEntriesProvider(current.period));

    Future<void> startCycle() async {
      if (await showStartCycleDialog(context, ref)) ref.read(selectedCycleProvider.notifier).select(null);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Records')),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-records', // tabs stay alive, so each FAB needs its own tag
        tooltip: 'Add entry',
        onPressed: () => context.push(hasAccounts ? '/entry/new' : '/accounts?add=1'),
        child: const Icon(Icons.add),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _PeriodHeader(
              nav: nav,
              totals: entries.value == null ? null : PeriodTotals.of(entries.value!),
              onStartCycle: current.isOpenCycle ? startCycle : null,
            ),
          ),
          if (!nav.usingCycles && hasAccounts)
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
                    onTap: () => context.push('/balance?cycle=${unbalancedPrevious.cycle!.id}'),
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
  const _PeriodHeader({required this.nav, required this.totals, this.onStartCycle});

  final PeriodNav nav;
  final PeriodTotals? totals;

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
          PeriodSwitcher(
            nav: nav,
            below: onStartCycle == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: FilledButton.tonalIcon(
                      onPressed: onStartCycle,
                      icon: const Icon(Icons.restart_alt, size: 18),
                      label: const Text('Start new cycle'),
                    ),
                  ),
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
