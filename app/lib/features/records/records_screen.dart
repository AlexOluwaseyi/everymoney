import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../entries/entry_list.dart';

/// Which month Records is showing. A Notifier is Riverpod's way to hold a
/// value plus the methods allowed to change it. Phase 2 replaces months with
/// pay cycles.
class SelectedMonth extends Notifier<DateTime> {
  @override
  DateTime build() => startOfMonth(DateTime.now());

  void previous() => state = addMonths(state, -1);
  void next() => state = addMonths(state, 1);
}

final selectedMonthProvider = NotifierProvider<SelectedMonth, DateTime>(SelectedMonth.new);

class RecordsScreen extends ConsumerWidget {
  const RecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(selectedMonthProvider);
    final entries = ref.watch(entriesProvider((from: month, to: addMonths(month, 1), accountId: null)));
    final hasAccounts = ref.watch(accountsProvider).value?.isNotEmpty ?? true;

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
              label: fmtMonth(month),
              totals: entries.value == null ? null : PeriodTotals.of(entries.value!),
              onPrevious: ref.read(selectedMonthProvider.notifier).previous,
              onNext: ref.read(selectedMonthProvider.notifier).next,
            ),
          ),
          ...entries.when(
            loading: () => [const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))],
            error: (e, _) => [SliverToBoxAdapter(child: Text('$e'))],
            data: (list) => [
              if (list.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyHint(
                    icon: Icons.receipt_long_outlined,
                    text: hasAccounts
                        ? 'Nothing recorded in ${fmtMonth(month)}. Tap + to add income, an expense or a transfer.'
                        : 'Start by adding your accounts: tap + to add your first one.',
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
  const _PeriodHeader({required this.label, required this.totals, required this.onPrevious, required this.onNext});

  final String label;
  final PeriodTotals? totals;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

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
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(tooltip: 'Previous month', onPressed: onPrevious, icon: const Icon(Icons.chevron_left)),
              SizedBox(
                width: 180,
                child: Text(label, textAlign: TextAlign.center, style: t.textTheme.titleMedium),
              ),
              IconButton(tooltip: 'Next month', onPressed: onNext, icon: const Icon(Icons.chevron_right)),
            ],
          ),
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
