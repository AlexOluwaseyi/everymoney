import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/investments.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../accounts/account_form.dart';
import '../accounts/account_style.dart';
import '../entries/entry_list.dart';
import 'investment_card.dart';

/// Every investment in one place: what you put in, what it's worth, the gain
/// or loss, and the totals. Each holding is an investment account, so its
/// top-ups and value updates are ordinary records in the books.
class InvestmentsScreen extends ConsumerStatefulWidget {
  const InvestmentsScreen({super.key, this.openAddForm = false});

  /// Set by the route `/more/investments?add=1` (the home-screen widget).
  final bool openAddForm;

  @override
  ConsumerState<InvestmentsScreen> createState() => _InvestmentsScreenState();
}

class _InvestmentsScreenState extends ConsumerState<InvestmentsScreen> {
  /// So that asking again while the form is open doesn't stack another.
  bool _formOpen = false;

  @override
  void initState() {
    super.initState();
    _maybeOpenForm();
  }

  // Already on this page: a visit with ?add=1 arrives here, not initState.
  @override
  void didUpdateWidget(InvestmentsScreen old) {
    super.didUpdateWidget(old);
    if (!old.openAddForm) _maybeOpenForm();
  }

  void _maybeOpenForm() {
    if (!widget.openAddForm) return;
    // Sheets can't open while the screen is still being built; wait a frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.go('/more/investments'); // drop ?add=1 so it doesn't reopen
      _addHolding();
    });
  }

  Future<void> _addHolding() async {
    if (_formOpen) return;
    _formOpen = true;
    await showAccountForm(context, initialKind: AccountKind.investment);
    _formOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accounts = ref.watch(accountsProvider).value;
    final entries = ref.watch(rawEntriesProvider).value;
    if (accounts == null || entries == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final all = [
      for (final a in accounts)
        if (a.account.kind == AccountKind.investment)
          (item: a, summary: investmentSummary(a.account, a.balance, entries)),
    ];
    final holdings = all.where((h) => !h.item.account.archived).toList();
    final closed = all.where((h) => h.item.account.archived).toList();
    // Closed ones count too, so what they made stays in the total.
    final total = all.fold(const InvestmentSummary(putIn: 0, value: 0), (s, h) => s + h.summary);

    return Scaffold(
      appBar: AppBar(title: const Text('Investments')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-investments',
        onPressed: _addHolding,
        icon: const Icon(Icons.add),
        label: const Text('New holding'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        children: [
          if (all.isEmpty)
            const EmptyHint(
              icon: Icons.show_chart,
              text:
                  'No investments yet. Add a holding (Bamboo, Risevest, a mutual fund, T-bills…) with what you put '
                  'in. Then, whenever you check your app, type what it’s worth here to see the gain or loss.',
            )
          else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('All investments', style: t.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        style: t.textTheme.bodyMedium,
                        children: [
                          TextSpan(
                            text:
                                'You put in ${Money.format(total.putIn)}'
                                '${total.takenOut > 0 ? ' and took out ${Money.format(total.takenOut)}' : ''}; '
                                'it is worth ${Money.format(total.value)} now: ',
                          ),
                          TextSpan(
                            text:
                                '${total.gain >= 0 ? 'a gain' : 'a loss'} of '
                                '${Money.format(total.gain.abs())}${returnLabel(total)}.',
                            style: TextStyle(
                              color: total.gain == 0
                                  ? null
                                  : total.gain > 0
                                  ? context.money.income
                                  : context.money.expense,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final h in holdings) _HoldingCard(item: h.item, summary: h.summary),
            if (closed.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Text('Closed', style: t.textTheme.titleSmall),
              ),
              for (final h in closed)
                Opacity(
                  opacity: .7,
                  child: _HoldingCard(item: h.item, summary: h.summary),
                ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                'Top-ups and withdrawals made outside the app are just recorded; ones to or from an account '
                'here are transfers. Neither counts as spending or income. '
                'Value updates are saved as gains or losses, which change your balances but not '
                'whether you gained or lost on your pay.',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HoldingCard extends StatelessWidget {
  const _HoldingCard({required this.item, required this.summary});
  final AccountWithBalance item;
  final InvestmentSummary summary;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final a = item.account;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/more/investments/${a.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AccountAvatar(a, radius: 18),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.name, style: t.textTheme.titleSmall),
                        if (investmentLabel(a) case final label?)
                          Text(label, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  InvestmentMenu(account: a),
                ],
              ),
              const SizedBox(height: 12),
              InvestmentFigures(summary),
              const SizedBox(height: 12),
              InvestmentActions(account: a, balance: item.balance),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Bamboo · US stocks": the platform (unless it's also the name) and type.
String? investmentLabel(Account a) {
  final parts = [
    if (a.institution != null && a.institution != a.name) a.institution!,
    if (a.investmentType != null) a.investmentType!,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}
