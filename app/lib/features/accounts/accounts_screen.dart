import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../cycles/cycle_button.dart';
import '../entries/entry_list.dart';
import '../entries/new_entry.dart';
import '../../data/repositories/books_repository.dart';
import '../books/unlock.dart';
import 'account_form.dart';
import 'account_style.dart';

class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key, this.openAddForm = false});

  /// Set by the route `/accounts?add=1` (e.g. "Add an account" in a picker).
  final bool openAddForm;

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  /// So that asking again while the form is open doesn't stack another.
  bool _formOpen = false;

  @override
  void initState() {
    super.initState();
    _maybeOpenForm();
  }

  // Tabs stay alive, so a later visit with ?add=1 arrives here, not initState.
  @override
  void didUpdateWidget(AccountsScreen old) {
    super.didUpdateWidget(old);
    if (widget.openAddForm && !old.openAddForm) _maybeOpenForm();
  }

  void _maybeOpenForm() {
    if (!widget.openAddForm) return;
    // Sheets can't open while the screen is still being built; wait a frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.go('/accounts'); // drop ?add=1 so it doesn't reopen
      _addAccount();
    });
  }

  Future<void> _addAccount({AccountKind? kind}) async {
    if (_formOpen) return;
    _formOpen = true;
    await showAccountForm(context, initialKind: kind);
    _formOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts'),
        actions: [
          IconButton(
            tooltip: 'Reorder accounts',
            icon: const Icon(Icons.swap_vert),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => const ReorderAccounts(),
            ),
          ),
          const CycleButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-accounts', // tabs stay alive, so each FAB needs its own tag
        tooltip: 'Add entry',
        onPressed: () => openNewEntry(context, ref),
        child: const Icon(Icons.add),
      ),
      body: accounts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) {
          final active = list.where((a) => !a.account.archived).toList();
          final archived = list.where((a) => a.account.archived).toList();
          // Money between you and other people sits apart from your own.
          final own = active.where((a) => a.account.kind != AccountKind.lent && !a.account.kind.isDebt).toList();
          final lent = active.where((a) => a.account.kind == AccountKind.lent).toList();
          final debts = active.where((a) => a.account.kind.isDebt).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              _TotalsCard([for (final a in active) if (a.account.countInTotal) a]),
              const SizedBox(height: 16),
              if (list.isEmpty)
                const EmptyHint(
                  icon: Icons.account_balance_outlined,
                  text: 'Add your salary account first, then every other bank, wallet or savings app you use. '
                      'Money you owe, and money people owe you, go here too.',
                ),
              for (final a in own) _AccountCard(a),
              if (lent.isNotEmpty) ...[
                _SectionHeader('Owed to you', total: [for (final a in lent) if (a.account.countInTotal) a]),
                for (final a in lent) _AccountCard(a),
              ],
              if (debts.isNotEmpty) ...[
                _SectionHeader('You owe', total: [for (final a in debts) if (a.account.countInTotal) a]),
                for (final a in debts) _AccountCard(a),
              ],
              if (archived.isNotEmpty) ...[
                const _SectionHeader('Archived'),
                for (final a in archived) Opacity(opacity: .55, child: _AccountCard(a)),
              ],
              const SizedBox(height: 12),
              // Wrap: side by side when there's room, stacked on narrow phones.
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _addAccount,
                    icon: const Icon(Icons.add),
                    label: const Text('Add new account'),
                  ),
                  // Straight to the investment form: platform and type.
                  OutlinedButton.icon(
                    onPressed: () => _addAccount(kind: AccountKind.investment),
                    icon: const Icon(Icons.show_chart),
                    label: const Text('Add investment'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard(this.accounts);
  final List<AccountWithBalance> accounts;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final money = context.money;
    // Loans you gave count as yours, but apart from money you can spend.
    var have = 0, owedToYou = 0, owe = 0;
    for (final a in accounts) {
      if (a.account.kind == AccountKind.lent) {
        owedToYou += a.balance;
      } else if (a.balance >= 0) {
        have += a.balance;
      } else {
        owe += -a.balance;
      }
    }
    final net = have + owedToYou - owe;
    Widget figure(String label, int v, Color? c) => Expanded(
          child: Column(
            children: [
              Text(label, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              FittedBox(child: Text(Money.format(v), style: t.textTheme.titleMedium?.copyWith(color: c))),
            ],
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text('All accounts', style: t.textTheme.labelLarge),
            FittedBox(
              child: Text(Money.format(net),
                  style: t.textTheme.headlineMedium?.copyWith(color: net < 0 ? money.expense : null)),
            ),
            const SizedBox(height: 12),
            Row(children: [
              figure('You have', have, money.income),
              figure('Owed to you', owedToYou, null),
              figure('You owe', owe, owe > 0 ? money.expense : null),
            ]),
          ],
        ),
      ),
    );
  }
}

/// A heading between groups of accounts, with the group's total if given.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, {this.total});
  final String title;
  final List<AccountWithBalance>? total;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    // Debts are negative balances; show what you owe as a plain amount.
    final sum = total?.fold<int>(0, (s, a) => s + a.balance).abs();
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(
        children: [
          Expanded(child: Text(title, style: t.textTheme.titleSmall)),
          if (sum != null)
            Text(Money.format(sum), style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

enum _Action { edit, toggleTotal, archive, delete }

class _AccountCard extends ConsumerWidget {
  const _AccountCard(this.item);
  final AccountWithBalance item;

  Future<void> _onAction(BuildContext context, WidgetRef ref, _Action action) async {
    final repo = ref.read(accountRepositoryProvider);
    final a = item.account;
    final messenger = ScaffoldMessenger.of(context);
    switch (action) {
      case _Action.edit:
        await showAccountForm(context, existing: a);
      case _Action.toggleTotal:
        await repo.update(a.id, AccountsCompanion(countInTotal: Value(!a.countInTotal)));
      case _Action.archive:
        await repo.setArchived(a.id, !a.archived);
      case _Action.delete:
        if (await repo.hasEntries(a.id)) {
          if (!context.mounted) return;
          final archive = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text('“${a.name}” has entries'),
              content: const Text('Deleting it would change past balances. Archive it instead? It will be hidden from pickers but its history stays.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Archive')),
              ],
            ),
          );
          if (archive == true) await repo.setArchived(a.id, true);
        } else {
          try {
            await repo.delete(a.id);
          } on BooksLockedException catch (e) {
            if (!context.mounted || !await offerUnlockAll(context, ref.read(booksRepositoryProvider), e)) return;
            await repo.delete(a.id);
          }
          messenger.showSnackBar(SnackBar(
            content: Text('Deleted ${a.name}'),
            persist: false,
            action: SnackBarAction(label: 'Undo', onPressed: () => repo.restore(a.id)),
          ));
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final a = item.account;
    final sub = [
      if (a.institution != null && a.institution != a.name) a.institution!,
      a.kind.label,
      if (!a.countInTotal && !a.archived) 'not in total',
    ].join(' · ');
    final card = Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        onTap: () => context.push('/accounts/${a.id}'),
        leading: AccountAvatar(a),
        title: Text(a.name, style: TextStyle(decoration: a.archived ? TextDecoration.lineThrough : null)),
        subtitle: Text(sub),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              Money.format(item.balance),
              style: t.textTheme.titleSmall?.copyWith(color: item.balance < 0 ? context.money.expense : null),
            ),
            PopupMenuButton<_Action>(
              tooltip: 'More',
              onSelected: (x) => _onAction(context, ref, x),
              itemBuilder: (_) => [
                const PopupMenuItem(value: _Action.edit, child: Text('Edit')),
                PopupMenuItem(
                  value: _Action.toggleTotal,
                  child: Text(a.countInTotal ? 'Leave out of total' : 'Count in total'),
                ),
                PopupMenuItem(value: _Action.archive, child: Text(a.archived ? 'Restore' : 'Archive')),
                const PopupMenuItem(value: _Action.delete, child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
    // Recorded but not counted: still here, just quieter. (Archived ones are
    // already dimmed by their section.)
    return a.countInTotal || a.archived ? card : Opacity(opacity: .6, child: card);
  }
}

/// Drag accounts into the order you want them listed (here, in pickers and
/// on Investments). Each drop is saved straight away.
class ReorderAccounts extends ConsumerStatefulWidget {
  const ReorderAccounts({super.key});

  @override
  ConsumerState<ReorderAccounts> createState() => _ReorderAccountsState();
}

class _ReorderAccountsState extends ConsumerState<ReorderAccounts> {
  /// A local copy, so a drop moves at once instead of waiting for the database.
  List<Account>? _order;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final order = _order ??= [
      for (final a in ref.watch(accountsProvider).value ?? const <AccountWithBalance>[])
        if (!a.account.archived) a.account,
    ];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Reorder accounts', style: t.textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Drag the handle to move an account.',
                  style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            ),
            Flexible(
              // ReorderableListView does the dragging; we only keep the list
              // in step and save it.
              child: ReorderableListView(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                // `to` already allows for the item leaving its old place.
                onReorderItem: (from, to) {
                  setState(() => order.insert(to, order.removeAt(from)));
                  ref.read(accountRepositoryProvider).reorder([for (final a in order) a.id]);
                },
                children: [
                  for (final (i, a) in order.indexed)
                    ListTile(
                      key: ValueKey(a.id),
                      leading: AccountAvatar(a),
                      title: Text(a.name),
                      subtitle: Text(a.kind.label),
                      trailing: ReorderableDragStartListener(
                        index: i,
                        child: Semantics(
                          label: 'Drag to move ${a.name}',
                          child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ),
          ],
        ),
      ),
    );
  }
}
