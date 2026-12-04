import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/goals.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../accounts/account_form.dart';
import '../accounts/account_style.dart';
import '../entries/entry_list.dart';
import '../entries/new_entry.dart';

/// Savings goals: savings or investment accounts with a target.
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider).value;
    final cycles = ref.watch(cyclesProvider).value ?? const <Cycle>[];
    if (accounts == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final goals = accounts.where((a) => !a.account.archived && a.account.goalTarget != null).toList();
    final candidates = accounts
        .where((a) =>
            !a.account.archived &&
            a.account.goalTarget == null &&
            (a.account.kind == AccountKind.savings || a.account.kind == AccountKind.investment))
        .toList();
    final unit = cycles.isEmpty ? 'month' : 'cycle';
    final periodDays = averagePeriodDays(cycles);

    return Scaffold(
      appBar: AppBar(title: const Text('Goals')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (goals.isEmpty)
            const EmptyHint(
              icon: Icons.flag_outlined,
              text: 'No goals yet. Give a savings account a target (an emergency fund, rent, school fees, a car) '
                  'and see how much to put away each cycle.',
            ),
          for (final g in goals) GoalCard(item: g, unit: unit, periodDays: periodDays),
          if (candidates.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
              child: Text('Set a goal on', style: Theme.of(context).textTheme.titleSmall),
            ),
            for (final c in candidates)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: AccountAvatar(c.account),
                title: Text(c.account.name),
                subtitle: Text(Money.format(c.balance)),
                trailing: OutlinedButton(
                  onPressed: () => showAccountForm(context, existing: c.account),
                  child: const Text('Set a goal'),
                ),
              ),
          ],
          const SizedBox(height: 12),
          Center(
            child: TextButton.icon(
              onPressed: () => context.go('/accounts?add=1'),
              icon: const Icon(Icons.add),
              label: const Text('New savings account'),
            ),
          ),
        ],
      ),
    );
  }
}

/// One goal: progress bar, how much is left, what to save per cycle.
/// Also shown on the account's own page.
class GoalCard extends ConsumerWidget {
  const GoalCard({super.key, required this.item, required this.unit, required this.periodDays});
  final AccountWithBalance item;
  final String unit;
  final double periodDays;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final a = item.account;
    final g = goalProgress(a, item.balance, now: DateTime.now(), periodDays: periodDays);
    final advice = g.reached
        ? 'Goal reached.'
        : g.overdue
            ? 'The target date (${fmtDate(g.due!)}) has passed: ${Money.format(g.remaining)} to go.'
            : g.perPeriod != null
                ? 'Put away about ${Money.format(g.perPeriod!)} a $unit to reach it by ${fmtDate(g.due!)} '
                    '(${g.periodsLeft} $unit${g.periodsLeft == 1 ? '' : 's'} left).'
                : '${Money.format(g.remaining)} to go. Set a date to see how much to save each $unit.';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              AccountAvatar(a, radius: 18),
              const SizedBox(width: 12),
              Expanded(child: Text(a.name, style: t.textTheme.titleSmall)),
              Text('${(g.share * 100).round()}%', style: t.textTheme.titleSmall),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: g.share,
                minHeight: 10,
                color: g.reached ? context.money.income : t.colorScheme.primary,
                backgroundColor: t.colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 6),
            Text('${Money.format(g.saved)} of ${Money.format(g.target)}', style: t.textTheme.bodyMedium),
            const SizedBox(height: 4),
            Text(advice,
                style: t.textTheme.bodySmall?.copyWith(
                    color: g.overdue ? t.colorScheme.error : t.colorScheme.onSurfaceVariant)),
            if (!g.reached) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: () => openNewEntry(context, ref, toAccountId: a.id),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add money'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
