import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/db/app_database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/books_repository.dart';
import '../books/unlock.dart';

/// Records money put into an investment. Opens the form for a new top-up, or
/// for [existing] (a top-up from outside) to change or remove it.
Future<void> showTopUp(BuildContext context, Account account, {Entry? existing}) {
  // A message from the last top-up would sit over this form's buttons.
  ScaffoldMessenger.of(context).removeCurrentSnackBar();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => TopUpForm(account: account, existing: existing),
  );
}

/// Where a top-up came from: null means "outside the app".
class TopUpForm extends ConsumerStatefulWidget {
  const TopUpForm({super.key, required this.account, this.existing});
  final Account account;
  final Entry? existing;

  @override
  ConsumerState<TopUpForm> createState() => _TopUpFormState();
}

class _TopUpFormState extends ConsumerState<TopUpForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late DateTime _when;

  /// The account the money came from, or null for "outside this app": you
  /// already paid it in your investment app and only want it recorded.
  String? _fromId;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(
      text: e == null ? '' : (e.amount / 100).toStringAsFixed(e.amount % 100 == 0 ? 0 : 2),
    );
    _note = TextEditingController(text: e?.note ?? '');
    _when = e?.occurredAt ?? DateTime.now();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      helpText: 'When you put it in',
    );
    if (d == null) return;
    // Today keeps the current time; an earlier day is recorded at midday.
    setState(() => _when = sameDay(d, DateTime.now()) ? DateTime.now() : d.add(const Duration(hours: 12)));
  }

  EntryDraft _draft() => EntryDraft(
    id: widget.existing?.id,
    kind: _fromId == null ? EntryKind.topUp : EntryKind.transfer,
    amount: Money.parse(_amount.text)!,
    accountId: _fromId ?? widget.account.id,
    toAccountId: _fromId == null ? null : widget.account.id,
    occurredAt: _when,
    note: _note.text,
  );

  /// Runs [action], offering to unlock balanced books if it is refused.
  Future<bool> _withUnlock(Future<void> Function() action) async {
    try {
      await action();
    } on CycleLockedException catch (e) {
      if (!mounted || !await offerUnlock(context, ref.read(booksRepositoryProvider), e)) return false;
      await action();
    }
    return true;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final repo = ref.read(entryRepositoryProvider);
    final draft = _draft();
    final messenger = ScaffoldMessenger.of(context);
    if (!await _withUnlock(() => repo.save(draft))) return;
    if (!mounted) return;
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${_isEdit ? 'Updated' : 'Recorded'} top-up of ${Money.format(draft.amount)} '
          'into ${widget.account.name}',
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final repo = ref.read(entryRepositoryProvider);
    final id = widget.existing!.id;
    final messenger = ScaffoldMessenger.of(context);
    if (!await _withUnlock(() => repo.delete(id))) return;
    if (!mounted) return;
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Top-up removed'),
        persist: false,
        action: SnackBarAction(label: 'Undo', onPressed: () => repo.restore(id)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final sources = (ref.watch(accountsProvider).value ?? const <AccountWithBalance>[])
        .where((a) => !a.account.archived && a.account.id != widget.account.id)
        .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${_isEdit ? 'Edit top-up of' : 'Top up'} ${widget.account.name}', style: t.textTheme.titleLarge),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                autofocus: !_isEdit,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Amount you put in',
                  prefixText: Money.prefix,
                  border: const OutlineInputBorder(),
                ),
                validator: (v) => (Money.parse(v ?? '') ?? 0) > 0 ? null : 'Enter the amount',
              ),
              const SizedBox(height: 12),
              if (!_isEdit) ...[
                DropdownMenu<String?>(
                  initialSelection: null,
                  expandedInsets: EdgeInsets.zero,
                  label: const Text('Paid from'),
                  onSelected: (id) => setState(() => _fromId = id),
                  dropdownMenuEntries: [
                    const DropdownMenuEntry(value: null, label: 'Outside this app (already paid)'),
                    for (final a in sources)
                      DropdownMenuEntry(value: a.account.id, label: '${a.account.name} (${Money.format(a.balance)})'),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _fromId == null
                      ? 'Just records it: no account here goes down. It counts as money put in, not as income.'
                      : 'A transfer: that account goes down by the same amount. It never counts as spending.',
                  style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
              ],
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
              const SizedBox(height: 12),
              FilledButton(onPressed: _save, child: Text(_isEdit ? 'Save changes' : 'Record top-up')),
              if (_isEdit)
                TextButton.icon(
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove this top-up'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
