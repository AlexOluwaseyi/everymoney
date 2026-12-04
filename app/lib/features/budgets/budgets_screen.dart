import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/icons.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/analysis.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/budget_repository.dart';
import '../cycles/cycle_button.dart';
import '../period/period_nav.dart';

/// Spending limits per category for the period on screen.
class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nav = ref.watch(periodNavProvider);
    final cats = ref.watch(categoriesProvider(CategoryKind.expense)).value;
    if (nav == null || cats == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final key = budgetKeyOf(nav.current);
    final budgets = ref.watch(budgetsProvider(key)).value ?? const <Budget>[];
    final source = nav.budgetSource;
    final prevKey = source == null ? null : budgetKeyOf(source);
    final prevBudgets = prevKey == null ? const <Budget>[] : ref.watch(budgetsProvider(prevKey)).value ?? const <Budget>[];
    final entries = ref.watch(periodEntriesProvider(nav.current.period)).value ?? const [];
    final spentBy = {for (final r in rankCategories(entries, EntryKind.expense)) r.category?.id: r.amount};

    final byCat = {for (final b in budgets) b.categoryId: b};
    final budgeted = [for (final c in cats) if (byCat[c.id] != null) (c, byCat[c.id]!)]
      ..sort((a, b) => (spentBy[b.$1.id] ?? 0).compareTo(spentBy[a.$1.id] ?? 0));
    final notBudgeted = [for (final c in cats) if (byCat[c.id] == null) c];
    final totalLimit = budgets.fold(0, (s, b) => s + b.limitAmount);
    final totalSpent = budgeted.fold(0, (s, x) => s + (spentBy[x.$1.id] ?? 0));

    final t = Theme.of(context);
    Widget section(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: Text(text, style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.primary)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Budgets'), actions: const [CycleButton()]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
        children: [
          PeriodSwitcher(nav: nav),
          _Totals(limit: totalLimit, spent: totalSpent),
          section('Budgeted this ${nav.unit}'),
          if (budgeted.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No limits for ${nav.current.label} yet.', style: t.textTheme.bodyLarge),
                    const SizedBox(height: 4),
                    Text(
                      prevBudgets.isEmpty
                          ? 'Set a limit on any category below.'
                          : 'Use last ${nav.unit}’s limits, or set new ones below.',
                      style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                    ),
                    if (prevBudgets.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => ref.read(budgetRepositoryProvider).copy(from: prevKey!, to: key),
                        icon: const Icon(Icons.content_copy, size: 18),
                        label: Text('Copy ${prevBudgets.length} limit${prevBudgets.length == 1 ? '' : 's'} '
                            'from ${source!.label}'),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            for (final (c, b) in budgeted)
              _BudgetRow(category: c, budget: b, spent: spentBy[c.id] ?? 0, periodKey: key),
          section('Not budgeted'),
          for (final c in notBudgeted)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: _CatAvatar(c),
              title: Text(c.name),
              subtitle: (spentBy[c.id] ?? 0) > 0 ? Text('Spent ${Money.format(spentBy[c.id]!)}') : null,
              trailing: OutlinedButton(
                onPressed: () => showLimitDialog(context, ref, category: c, periodKey: key),
                child: const Text('Set budget'),
              ),
            ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.limit, required this.spent});
  final int limit, spent;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final money = context.money;
    final left = limit - spent;
    Widget fig(String name, int v, Color? c) => Expanded(
          child: Column(
            children: [
              Text(name, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              FittedBox(child: Text(Money.format(v), style: t.textTheme.titleSmall?.copyWith(color: c))),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(children: [
        fig('TOTAL BUDGET', limit, null),
        fig('SPENT', spent, money.expense),
        fig(left < 0 ? 'OVER' : 'LEFT', left.abs(), left < 0 ? money.expense : money.income),
      ]),
    );
  }
}

class _CatAvatar extends StatelessWidget {
  const _CatAvatar(this.c);
  final Category c;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        backgroundColor: Color(c.colorValue),
        foregroundColor: Colors.white,
        child: Icon(iconFor(c.iconKey), size: 20),
      );
}

/// One budgeted category: spent of limit, a meter, and what's left or over.
class _BudgetRow extends ConsumerWidget {
  const _BudgetRow({required this.category, required this.budget, required this.spent, required this.periodKey});
  final Category category;
  final Budget budget;
  final int spent;
  final String periodKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final limit = budget.limitAmount;
    final over = spent > limit;
    final ratio = limit == 0 ? (spent > 0 ? 1.0 : 0.0) : (spent / limit).clamp(0.0, 1.0);
    final barColor = over ? t.colorScheme.error : t.colorScheme.primary;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showLimitDialog(context, ref, category: category, periodKey: periodKey, existing: budget),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _CatAvatar(category),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(category.name, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 8,
                        color: barColor,
                        backgroundColor: t.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Over budget is said in words with an icon, not only red.
                    // Wrap, so on a narrow phone the two parts stack instead
                    // of overflowing.
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          if (over) ...[
                            Icon(Icons.warning_amber_rounded, size: 16, color: t.colorScheme.error),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            over ? '${Money.format(spent - limit)} over' : '${Money.format(limit - spent)} left',
                            style: t.textTheme.bodySmall?.copyWith(
                              color: over ? t.colorScheme.error : t.colorScheme.onSurfaceVariant,
                              fontWeight: over ? FontWeight.w600 : null,
                            ),
                          ),
                        ]),
                        Text('${Money.format(spent)} of ${Money.format(limit)}', style: t.textTheme.bodySmall),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Set, change or remove one category's limit.
Future<void> showLimitDialog(
  BuildContext context,
  WidgetRef ref, {
  required Category category,
  required String periodKey,
  Budget? existing,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _LimitDialog(
        repo: ref.read(budgetRepositoryProvider),
        category: category,
        periodKey: periodKey,
        existing: existing,
      ),
    );

/// A StatefulWidget, so the text controller is disposed by the dialog's own
/// `dispose()`, which runs only once the dialog has fully gone. Disposing it
/// right after `showDialog` returns is too early: the dialog is still on
/// screen, animating closed, and would use a dead controller.
class _LimitDialog extends StatefulWidget {
  const _LimitDialog({required this.repo, required this.category, required this.periodKey, this.existing});
  final BudgetRepository repo;
  final Category category;
  final String periodKey;
  final Budget? existing;

  @override
  State<_LimitDialog> createState() => _LimitDialogState();
}

class _LimitDialogState extends State<_LimitDialog> {
  late final _ctrl = TextEditingController(
    text: switch (widget.existing?.limitAmount) {
      null => '',
      final v => (v / 100).toStringAsFixed(v % 100 == 0 ? 0 : 2),
    },
  );
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = Money.parse(_ctrl.text);
    if (v == null || v < 0) {
      setState(() => _error = 'Enter an amount');
      return;
    }
    await widget.repo.setLimit(categoryId: widget.category.id, periodKey: widget.periodKey, limit: v);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.category.name),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          labelText: 'Limit for this period',
          prefixText: Money.prefix,
          errorText: _error,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        if (widget.existing != null)
          TextButton(
            onPressed: () async {
              await widget.repo.remove(widget.existing!.id);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Remove'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
