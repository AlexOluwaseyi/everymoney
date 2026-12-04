import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/investments.dart';
import '../../data/providers.dart';
import '../../data/repositories/books_repository.dart';
import '../books/unlock.dart';
import '../accounts/account_form.dart';
import 'top_up.dart';
import 'withdraw.dart';
import 'value_chart.dart';

/// Put in / worth now / gain or loss, side by side, and what was taken out.
class InvestmentFigures extends StatelessWidget {
  const InvestmentFigures(this.s, {super.key});
  final InvestmentSummary s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final up = s.gain >= 0;
    Widget fig(String label, String value, {Color? color}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: t.textTheme.titleSmall?.copyWith(color: color)),
          ),
        ],
      ),
    );
    final row = Row(
      children: [
        fig('Put in', Money.format(s.putIn)),
        fig('Worth now', Money.format(s.value)),
        fig(
          up ? 'Gain' : 'Loss',
          '${Money.format(s.gain, signed: true)}${returnLabel(s)}',
          color: s.gain == 0 ? null : (up ? context.money.income : context.money.expense),
        ),
      ],
    );
    if (s.takenOut == 0) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        const SizedBox(height: 6),
        Text(
          'Taken out so far: ${Money.format(s.takenOut)} (counted in the gain)',
          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// " (+13.0%)", or nothing when nothing was put in.
String returnLabel(InvestmentSummary s) =>
    s.rate == null ? '' : ' (${s.gain >= 0 ? '+' : '−'}${(s.rate!.abs() * 100).toStringAsFixed(1)}%)';

enum _Manage { edit, close, reopen, delete }

/// The ⋮ menu for an investment: edit, close or reopen, delete.
/// [leaveOnDelete] goes back a page after deleting, for its own page.
class InvestmentMenu extends ConsumerWidget {
  const InvestmentMenu({super.key, required this.account, this.leaveOnDelete = false});
  final Account account;
  final bool leaveOnDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PopupMenuButton<_Manage>(
    tooltip: 'More for ${account.name}',
    onSelected: (m) async {
      final repo = ref.read(accountRepositoryProvider);
      switch (m) {
        case _Manage.edit:
          await showAccountForm(context, existing: account);
        case _Manage.close:
          await repo.setArchived(account.id, true);
        case _Manage.reopen:
          await repo.setArchived(account.id, false);
        case _Manage.delete:
          await deleteInvestment(context, ref, account, leavePage: leaveOnDelete);
      }
    },
    itemBuilder: (_) => [
      const PopupMenuItem(value: _Manage.edit, child: Text('Edit')),
      if (account.archived)
        const PopupMenuItem(value: _Manage.reopen, child: Text('Reopen'))
      else
        const PopupMenuItem(value: _Manage.close, child: Text('Close (keep its history)')),
      const PopupMenuItem(value: _Manage.delete, child: Text('Delete')),
    ],
  );
}

/// "Update value", "Top up" and "Withdraw", for an open investment.
class InvestmentActions extends StatelessWidget {
  const InvestmentActions({super.key, required this.account, required this.balance});
  final Account account;
  final int balance;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      FilledButton.tonalIcon(
        onPressed: () => showUpdateValue(context, account, balance),
        icon: const Icon(Icons.trending_up, size: 18),
        label: const Text('Update value'),
      ),
      OutlinedButton.icon(
        // Already paid in your investment app, or from one of your accounts
        // here: either way it adds to "put in", never spending.
        onPressed: () => showTopUp(context, account),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Top up'),
      ),
      OutlinedButton.icon(
        onPressed: () => showWithdraw(context, account, balance),
        icon: const Icon(Icons.remove, size: 18),
        label: const Text('Withdraw'),
      ),
    ],
  );
}

/// Deletes an investment. With no records it just goes (with Undo). With
/// records, it explains the choice: delete it and all its records (for one
/// added by mistake), or close it and keep its history (for one cashed out).
Future<void> deleteInvestment(BuildContext context, WidgetRef ref, Account a, {bool leavePage = false}) async {
  final repo = ref.read(accountRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final records = (ref.read(rawEntriesProvider).value ?? const <Entry>[])
      .where((e) => e.accountId == a.id || e.toAccountId == a.id)
      .length;

  final choice = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Delete “${a.name}”?'),
      content: Text(
        records == 0
            ? 'It has no records yet.'
            : 'It has $records record${records == 1 ? '' : 's'}. Deleting removes the investment and all of them, '
                  'including top-ups, withdrawals and transfers to or from your accounts, as if you had never added it. '
                  'Those accounts’ balances change back.\n\n'
                  'Sold it or cashed it out? Close it instead: it keeps its history and what it made.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        if (records > 0 && !a.archived)
          TextButton(onPressed: () => Navigator.pop(c, 'close'), child: const Text('Close instead')),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(c).colorScheme.error,
            foregroundColor: Theme.of(c).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(c, 'delete'),
          child: Text(records == 0 ? 'Delete' : 'Delete everything'),
        ),
      ],
    ),
  );
  if (choice == 'close') {
    await repo.setArchived(a.id, true);
    return;
  }
  if (choice != 'delete' || !context.mounted) return;

  DateTime at;
  try {
    at = await repo.deleteWithRecords(a.id);
  } on BooksLockedException catch (e) {
    if (!context.mounted || !await offerUnlockAll(context, ref.read(booksRepositoryProvider), e)) return;
    at = await repo.deleteWithRecords(a.id);
  }
  if (leavePage && context.mounted) Navigator.of(context).maybePop();
  messenger.showSnackBar(
    SnackBar(
      content: Text('Deleted ${a.name}${records == 0 ? '' : ' and its $records record${records == 1 ? '' : 's'}'}'),
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: () => repo.restoreWithRecords(a.id, at)),
    ),
  );
}

/// Asks what the investment is worth today and records the difference.
Future<void> showUpdateValue(BuildContext context, Account account, int balance) => showDialog<void>(
  context: context,
  builder: (_) => _UpdateValueDialog(account: account, current: balance),
);

/// On an investment account's page: the figures, the actions, and how its
/// value has moved over time.
class InvestmentCard extends ConsumerWidget {
  const InvestmentCard({super.key, required this.account, required this.balance});
  final Account account;
  final int balance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final entries = ref.watch(rawEntriesProvider).value ?? const <Entry>[];
    final s = investmentSummary(account, balance, entries);
    final history = valueHistory(account, entries);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InvestmentFigures(s),
              const SizedBox(height: 12),
              Text(
                'Open your investment app and type the value it shows. The difference is saved as a gain or loss.',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: account.archived
                        ? Text('Closed', style: t.textTheme.labelLarge)
                        : InvestmentActions(account: account, balance: balance),
                  ),
                  InvestmentMenu(account: account, leaveOnDelete: true),
                ],
              ),
              if (history.length > 1) ...[
                const SizedBox(height: 20),
                Text('How it has grown', style: t.textTheme.titleSmall),
                const SizedBox(height: 8),
                ValueChart(points: history),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UpdateValueDialog extends ConsumerStatefulWidget {
  const _UpdateValueDialog({required this.account, required this.current});
  final Account account;
  final int current;

  @override
  ConsumerState<_UpdateValueDialog> createState() => _UpdateValueDialogState();
}

class _UpdateValueDialogState extends ConsumerState<_UpdateValueDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = Money.parse(_ctrl.text);
    if (v == null || v < 0) {
      setState(() => _error = 'Enter the value your app shows');
      return;
    }
    final repo = ref.read(investmentRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    int diff;
    try {
      diff = await repo.updateValue(widget.account.id, v);
    } on CycleLockedException catch (e) {
      if (!mounted || !await offerUnlock(context, ref.read(booksRepositoryProvider), e)) return;
      diff = await repo.updateValue(widget.account.id, v);
    }
    if (!mounted) return;
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          diff == 0
              ? 'No change'
              : '${diff > 0 ? 'Gain' : 'Loss'} of ${Money.format(diff.abs())} recorded on ${widget.account.name}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Update ${widget.account.name}'),
    content: TextField(
      controller: _ctrl,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        labelText: 'What it’s worth today',
        helperText: 'Records say ${Money.format(widget.current)}',
        prefixText: Money.prefix,
        errorText: _error,
        border: const OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
