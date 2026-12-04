import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../entries/entry_list.dart';
import '../entries/new_entry.dart';
import '../../data/goals.dart';
import '../goals/goals_screen.dart';
import '../investments/investment_card.dart';
import 'account_form.dart';
import 'account_style.dart';

/// One account: its balance and every entry that touched it, including
/// transfers in and out.
class AccountDetailScreen extends ConsumerWidget {
  const AccountDetailScreen({super.key, required this.accountId});
  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final item = ref.watch(accountsProvider).value?.where((a) => a.account.id == accountId).firstOrNull;
    final entries = ref.watch(entriesProvider((from: null, to: null, accountId: accountId)));

    if (item == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final a = item.account;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Account details'),
        actions: [
          IconButton(
            tooltip: 'Edit account',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showAccountForm(context, existing: a),
          ),
        ],
      ),
      // Archived accounts can still take records: archiving only hides an
      // account from pickers and the total.
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-account-detail',
        tooltip: 'Add entry to ${a.name}',
        onPressed: () => openNewEntry(context, ref, accountId: a.id),
        child: const Icon(Icons.add),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      AccountAvatar(a, radius: 26),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(a.name, style: t.textTheme.titleMedium),
                            Text(
                              Money.format(item.balance),
                              style: t.textTheme.headlineSmall?.copyWith(
                                color: item.balance < 0 ? context.money.expense : null,
                              ),
                            ),
                            Text(
                              'Started at ${Money.format(a.openingBalance)} on ${fmtDate(a.openingAt)}',
                              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                            ),
                            if (a.kind.moneyHint != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(a.kind.moneyHint!, style: t.textTheme.bodySmall),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (a.kind == AccountKind.investment)
            SliverToBoxAdapter(child: InvestmentCard(account: a, balance: item.balance)),
          if (a.goalTarget != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: GoalCard(
                  item: item,
                  unit: (ref.watch(cyclesProvider).value ?? const []).isEmpty ? 'month' : 'cycle',
                  periodDays: averagePeriodDays(ref.watch(cyclesProvider).value ?? const []),
                ),
              ),
            ),
          ...entries.when(
            loading: () => [const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))],
            error: (e, _) => [SliverToBoxAdapter(child: Text('$e'))],
            data: (list) => [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text('${list.length} records in this account', style: t.textTheme.titleSmall),
                ),
              ),
              if (list.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyHint(icon: Icons.receipt_long_outlined, text: 'Nothing recorded in this account yet.'),
                )
              else
                EntryListSliver(entries: list, forAccountId: accountId),
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          ),
        ],
      ),
    );
  }
}
