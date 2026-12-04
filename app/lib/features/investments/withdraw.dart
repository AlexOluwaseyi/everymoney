import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/db/app_database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/books_repository.dart';
import '../books/unlock.dart';

/// Takes money out of an investment, some or all of it.
Future<void> showWithdraw(BuildContext context, Account account, int balance) {
  ScaffoldMessenger.of(context).removeCurrentSnackBar();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => WithdrawForm(account: account, balance: balance),
  );
}

class WithdrawForm extends ConsumerStatefulWidget {
  const WithdrawForm({super.key, required this.account, required this.balance});
  final Account account;

  /// What it's worth by the records, right now.
  final int balance;

  @override
  ConsumerState<WithdrawForm> createState() => _WithdrawFormState();
}

class _WithdrawFormState extends ConsumerState<WithdrawForm> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _when = DateTime.now();

  /// Where the money went: one of your accounts, or null for outside the app.
  String? _toId;

  /// After taking everything out, hide the holding (its history stays).
  bool _close = true;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _typed => Money.parse(_amount.text);
  bool get _all => (_typed ?? 0) >= widget.balance && widget.balance > 0;

  void _everything() => _amount.text = (widget.balance / 100).toStringAsFixed(widget.balance % 100 == 0 ? 0 : 2);

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      helpText: 'When you took it out',
    );
    if (d == null) return;
    setState(() => _when = sameDay(d, DateTime.now()) ? DateTime.now() : d.add(const Duration(hours: 12)));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = _typed!;
    final repo = ref.read(investmentRepositoryProvider);
    final accounts = ref.read(accountRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final close = _all && _close;
    Future<int> run() => repo.withdraw(widget.account.id, amount, at: _when, toAccountId: _toId, note: _note.text);

    int extra;
    try {
      extra = await run();
    } on CycleLockedException catch (e) {
      if (!mounted || !await offerUnlock(context, ref.read(booksRepositoryProvider), e)) return;
      extra = await run();
    }
    if (close) await accounts.setArchived(widget.account.id, true);
    if (!mounted) return;
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          [
            'Withdrew ${Money.format(amount)} from ${widget.account.name}.',
            if (extra > 0) 'Recorded a gain of ${Money.format(extra)} first.',
            if (close) 'It’s now closed.',
          ].join(' '),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final destinations = (ref.watch(accountsProvider).value ?? const <AccountWithBalance>[])
        .where((a) => !a.account.archived && a.account.id != widget.account.id)
        .toList();
    final over = (_typed ?? 0) - widget.balance;
    final muted = t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Withdraw from ${widget.account.name}', style: t.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('Worth ${Money.format(widget.balance)} by your records', style: muted),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Amount you took out',
                  prefixText: Money.prefix,
                  border: const OutlineInputBorder(),
                ),
                validator: (v) => (Money.parse(v ?? '') ?? 0) > 0 ? null : 'Enter the amount',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: widget.balance > 0 ? _everything : null,
                  icon: const Icon(Icons.select_all, size: 18),
                  label: const Text('Withdraw everything'),
                ),
              ),
              if (over > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'That’s ${Money.format(over)} more than your records say it’s worth, so it must have grown. '
                    'The difference is recorded as a gain first.',
                    style: muted,
                  ),
                ),
              DropdownMenu<String?>(
                initialSelection: null,
                expandedInsets: EdgeInsets.zero,
                label: const Text('Paid into'),
                onSelected: (id) => setState(() => _toId = id),
                dropdownMenuEntries: [
                  const DropdownMenuEntry(value: null, label: 'Outside this app'),
                  for (final a in destinations) DropdownMenuEntry(value: a.account.id, label: a.account.name),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _toId == null
                    ? 'Just records it: no account here goes up. It doesn’t count as income.'
                    : 'A transfer: that account goes up by the same amount. It doesn’t count as income.',
                style: muted,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(fmtDate(_when)),
                trailing: TextButton(onPressed: _pickDate, child: const Text('Change')),
              ),
              TextField(
                controller: _note,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Note (optional)', border: OutlineInputBorder()),
              ),
              if (_all)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _close,
                  onChanged: (v) => setState(() => _close = v ?? false),
                  title: const Text('Close this investment'),
                  subtitle: const Text('It moves to “Closed”, with its history and what it made.'),
                ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _save, child: const Text('Withdraw')),
            ],
          ),
        ),
      ),
    );
  }
}
