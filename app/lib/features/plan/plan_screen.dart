import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/analysis.dart';
import '../../data/db/app_database.dart';
import '../../data/plan.dart';
import '../../data/providers.dart';
import '../period/period_nav.dart';

/// The period you're in now (not whichever one is on screen elsewhere) and
/// up to three finished ones before it, to learn your habits from.
({PeriodInfo current, List<PeriodInfo> finished, String unit}) _periods(List<Cycle> cycles, DateTime? earliest) {
  final now = DateTime.now();
  if (cycles.isEmpty) {
    PeriodInfo month(DateTime m) => PeriodInfo(period: monthPeriod(m), label: fmtMonth(m), detail: '');
    final m = startOfMonth(now);
    return (current: month(m), finished: [for (var i = 3; i >= 1; i--) month(addMonths(m, -i))], unit: 'month');
  }
  final all = cyclePeriods(cycles, earliestEntry: earliest);
  final current = all.last;
  final finished = all.where((p) => p.cycle != null && p.cycle!.endAt != null).toList();
  return (current: current, finished: finished.sublist(max(0, finished.length - 3)), unit: 'cycle');
}

/// Assumptions the person can override, stored in Prefs as kobo.
const _keys = (income: 'plan.income', spending: 'plan.spending', saving: 'plan.saving', debt: 'plan.debt');

class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cycles = ref.watch(cyclesProvider).value;
    final accounts = ref.watch(accountsProvider).value;
    final prefs = ref.watch(prefsProvider).value;
    if (cycles == null || accounts == null || prefs == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final ps = _periods(cycles, ref.watch(earliestEntryProvider).value);
    final finished = [for (final p in ps.finished) ref.watch(periodEntriesProvider(p.period)).value];
    final current = ref.watch(periodEntriesProvider(ps.current.period)).value;
    final budgets = ref.watch(budgetsProvider(budgetKeyOf(ps.current))).value;
    if (finished.contains(null) || current == null || budgets == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final habits = habitsOf([for (final f in finished) if (f!.isNotEmpty) f]);
    final ranked = rankCategories(current, EntryKind.expense);
    final spentBy = {for (final r in ranked) r.category?.id: r.amount};
    final spentSoFar = ranked.fold(0, (s, r) => s + r.amount);

    // What's still to spend this period: what's left in each budget, or,
    // without budgets, what's left of your usual spending.
    final budgetLeft = budgets.fold(0, (s, b) => s + max(0, b.limitAmount - (spentBy[b.categoryId] ?? 0)));
    final stillToSpend = budgets.isNotEmpty ? budgetLeft : max(0, habits.spending - spentSoFar);
    final budgetTotal = budgets.fold(0, (s, b) => s + b.limitAmount);

    // Stored as whole kobo (see _Assumption._save), so read it back as an
    // int, not as typed naira.
    int? override(String key) => int.tryParse(prefs[key] ?? '');
    final auto = (
      income: habits.income,
      spending: budgets.isNotEmpty ? budgetTotal : habits.spending,
      saving: habits.saving,
      debt: habits.debtRepayments,
    );
    final plan = buildPlan(
      cashNow: accounts.where((a) => spendableKinds.contains(a.account.kind)).fold(0, (s, a) => s + a.balance),
      stillToSpend: stillToSpend,
      income: override(_keys.income) ?? auto.income,
      spending: override(_keys.spending) ?? auto.spending,
      saving: override(_keys.saving) ?? auto.saving,
      debtRepayments: override(_keys.debt) ?? auto.debt,
      unit: ps.unit,
    );

    final top = [for (final r in ranked.take(2)) r.category?.name ?? 'Uncategorised'];
    final tip = plan.short
        ? 'To close the ${Money.format(-plan.end)} gap: spend less${top.isEmpty ? '' : ' (your biggest are ${top.join(' and ')})'}, '
            'save a little less for one ${ps.unit}, or ask for money owed to you.'
        : plan.tight
            ? 'You’ll get through, but with little room. Watch small everyday spending.'
            : 'You should have room to spare. Consider putting ${Money.format((plan.end / 2).round())} towards a goal.';

    final t = Theme.of(context);
    final money = context.money;
    final c = t.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text('Plan the next ${ps.unit}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Card(
            color: c.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Chip(
                    avatar: Icon(plan.short ? Icons.trending_down : Icons.trending_up,
                        color: plan.short ? money.expense : money.income),
                    label: Text(plan.short ? 'Short' : 'Covered'),
                    backgroundColor: c.surface,
                    side: BorderSide.none,
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(Money.format(plan.end, signed: true),
                        style: t.textTheme.displaySmall?.copyWith(color: c.onPrimaryContainer, fontWeight: FontWeight.w300)),
                  ),
                  Text('left in your everyday accounts at the end of next ${ps.unit}',
                      style: t.textTheme.labelMedium?.copyWith(color: c.onPrimaryContainer)),
                  const SizedBox(height: 12),
                  Text(tip, style: t.textTheme.bodyMedium?.copyWith(color: c.onPrimaryContainer)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('How it adds up', style: t.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  for (final l in plan.lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l.label),
                            if (l.note != null)
                              Text(l.note!, style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                          ]),
                        ),
                        Text(Money.format(l.amount, signed: true),
                            style: TextStyle(color: l.amount < 0 ? money.expense : (l.amount > 0 ? money.income : null))),
                      ]),
                    ),
                  const Divider(),
                  Row(children: [
                    Expanded(child: Text('Left at the end', style: t.textTheme.titleSmall)),
                    Text(Money.format(plan.end, signed: true),
                        style: t.textTheme.titleSmall?.copyWith(color: plan.short ? money.expense : money.income)),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Your assumptions', style: t.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    habits.periods == 0
                        ? 'No finished ${ps.unit}s yet to learn from. Type what you expect.'
                        : 'Worked out from your last ${habits.periods} ${ps.unit}${habits.periods == 1 ? '' : 's'}'
                            '${budgets.isNotEmpty ? ' and this ${ps.unit}’s budgets' : ''}. Leave a box empty to use it.',
                    style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  _Assumption(label: 'Income next ${ps.unit}', prefKey: _keys.income, auto: auto.income, prefs: prefs),
                  _Assumption(label: 'Spending next ${ps.unit}', prefKey: _keys.spending, auto: auto.spending, prefs: prefs),
                  _Assumption(label: 'Savings & investing', prefKey: _keys.saving, auto: auto.saving, prefs: prefs),
                  _Assumption(label: 'Debt repayments', prefKey: _keys.debt, auto: auto.debt, prefs: prefs),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One editable assumption. Empty means "use the automatic figure".
class _Assumption extends ConsumerStatefulWidget {
  const _Assumption({required this.label, required this.prefKey, required this.auto, required this.prefs});
  final String label;
  final String prefKey;
  final int auto;
  final Map<String, String> prefs;

  @override
  ConsumerState<_Assumption> createState() => _AssumptionState();
}

class _AssumptionState extends ConsumerState<_Assumption> {
  late final _ctrl = TextEditingController(text: _shown(widget.prefs[widget.prefKey]));

  static String _shown(String? kobo) {
    final v = int.tryParse(kobo ?? '');
    return v == null ? '' : (v / 100).toStringAsFixed(v % 100 == 0 ? 0 : 2);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save(String text) {
    final repo = ref.read(prefsRepositoryProvider);
    final v = Money.parse(text);
    if (text.trim().isEmpty || v == null) {
      repo.remove(widget.prefKey);
    } else {
      repo.set(widget.prefKey, '${v.abs()}');
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: _save,
          decoration: InputDecoration(
            labelText: widget.label,
            // The field already shows "₦ " in front, so no symbol here.
            hintText: '${Money.format(widget.auto).replaceFirst(Money.symbol, '')} (automatic)',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            prefixText: Money.prefix,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      );
}
