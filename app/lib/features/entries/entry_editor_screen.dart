import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../../core/icons.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/books_repository.dart';
import '../accounts/account_style.dart';
import '../books/unlock.dart';
import '../cycles/start_cycle.dart';
import 'calculator.dart';
import 'keypad.dart';
import 'pickers.dart';

/// Add or edit one entry. Opened full-screen at `/entry/new` or `/entry/<id>`.
///
/// This is a *ConsumerStatefulWidget*: "Stateful" because the form keeps
/// local, short-lived state (what you've typed so far) in its State object;
/// "Consumer" because it also reads Riverpod providers (accounts, categories).
/// Rule of thumb: state only this screen cares about lives in the widget;
/// state shared across screens lives in providers / the database.
class EntryEditorScreen extends ConsumerStatefulWidget {
  const EntryEditorScreen({
    super.key,
    this.entryId,
    this.initialKind,
    this.initialAccountId,
    this.initialToAccountId,
    this.request,
  });

  final String? entryId;
  final EntryKind? initialKind;
  final String? initialAccountId;

  /// For "Add money" on a goal: a transfer into this account.
  final String? initialToAccountId;

  /// Changes when a home-screen widget button is tapped while this is open:
  /// time to switch to [initialKind].
  final Object? request;

  @override
  ConsumerState<EntryEditorScreen> createState() => _EntryEditorScreenState();
}

class _EntryEditorScreenState extends ConsumerState<EntryEditorScreen> {
  EntryKind _kind = EntryKind.expense;
  String? _accountId;
  String? _toAccountId;
  String? _categoryId;

  /// Set only when the entry is moved to a cycle other than its date's.
  String? _cycleId;
  DateTime _when = DateTime.now();
  Calculator _calc = Calculator();
  final _note = TextEditingController();
  final _keysFocus = FocusNode(debugLabel: 'keypad');
  String? _error;
  bool _loading = false;
  bool _saving = false;

  bool get _editing => widget.entryId != null;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind ?? EntryKind.expense;
    _accountId = widget.initialAccountId;
    _toAccountId = widget.initialToAccountId;
    _load();
  }

  @override
  void didUpdateWidget(EntryEditorScreen old) {
    super.didUpdateWidget(old);
    if (widget.request != old.request && widget.initialKind != null) _setKind(widget.initialKind!);
  }

  /// initState can't be async, so loading happens here and calls setState
  /// when done. `mounted` guards against the screen closing meanwhile.
  Future<void> _load() async {
    if (_editing) {
      setState(() => _loading = true);
      final e = await ref.read(entryRepositoryProvider).getById(widget.entryId!);
      if (!mounted) return;
      if (e == null) {
        context.pop();
        return;
      }
      setState(() {
        _loading = false;
        _kind = e.kind;
        _accountId = e.accountId;
        _toAccountId = e.toAccountId;
        _categoryId = e.categoryId;
        _cycleId = e.cycleId;
        _when = e.occurredAt;
        _calc = Calculator.fromKobo(e.amount);
        _note.text = e.note;
      });
    } else if (_accountId == null) {
      // Default to the last account used, else the first one you have.
      // `.future` waits for the stream's first value instead of maybe-null.
      final accounts = (await ref.read(accountsProvider.future)).where((a) => !a.account.archived);
      final last = await ref.read(prefsRepositoryProvider).get('lastAccountId');
      final pick = accounts.any((a) => a.account.id == last) ? last : accounts.firstOrNull?.account.id;
      if (mounted && pick != null) setState(() => _accountId ??= pick);
    }
  }

  @override
  void dispose() {
    // Controllers and focus nodes hold resources; State must release them.
    _note.dispose();
    _keysFocus.dispose();
    super.dispose();
  }

  void _onKey(KeyAction a) {
    _keysFocus.requestFocus(); // tapping the pad takes typing away from the note
    setState(() {
      _error = null;
      switch (a) {
        case DigitKey(:final digit):
          _calc.digit(digit);
        case DotKey():
          _calc.dot();
        case OpKey(:final op):
          _calc.op(op);
        case EqualsKey():
          if (!_calc.equals()) _error = 'That sum doesn’t work out to an amount above zero.';
        case BackspaceKey():
          _calc.backspace();
      }
    });
  }

  KeyEventResult _onHardwareKey(FocusNode _, KeyEvent event) {
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      _save();
      return KeyEventResult.handled;
    }
    final a = keyActionFor(event);
    if (a == null) return KeyEventResult.ignored;
    _onKey(a);
    return KeyEventResult.handled;
  }

  void _setKind(EntryKind k) => setState(() {
        if (k == _kind) return;
        _kind = k;
        _categoryId = null; // income and expense categories differ
        _error = null;
      });

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 366)),
    );
    if (d != null) setState(() => _when = DateTime(d.year, d.month, d.day, _when.hour, _when.minute));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (t != null) setState(() => _when = DateTime(_when.year, _when.month, _when.day, t.hour, t.minute));
  }

  String? _validate(int? amount) {
    if (amount == null) return 'That sum can’t be worked out.';
    if (amount <= 0) return 'Enter an amount above zero.';
    if (_accountId == null) return _kind == EntryKind.transfer ? 'Choose where the money comes from.' : 'Choose an account.';
    if (_kind == EntryKind.transfer) {
      if (_toAccountId == null) return 'Choose where the money goes.';
      if (_toAccountId == _accountId) return 'Pick two different accounts.';
    } else if (_categoryId == null) {
      return 'Choose a category.';
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    final amount = _calc.evaluate();
    final problem = _validate(amount);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() => _saving = true);
    // Grab what we need from `context` before the screen closes.
    final messenger = ScaffoldMessenger.of(context);
    final draft = EntryDraft(
      id: widget.entryId,
      kind: _kind,
      amount: amount!,
      accountId: _accountId!,
      toAccountId: _toAccountId,
      categoryId: _categoryId,
      occurredAt: _when,
      note: _note.text,
      cycleId: _cycleId,
    );
    if (!await _whileUnlocked(() => ref.read(entryRepositoryProvider).save(draft))) {
      if (mounted) setState(() => _saving = false);
      return;
    }
    await ref.read(prefsRepositoryProvider).set('lastAccountId', _accountId!);
    if (!mounted) return;

    // Salary just came in? Offer to start a cycle at that moment, unless a
    // cycle started in the last week (a second salary-like payment).
    final cycleRepo = ref.read(cycleRepositoryProvider);
    final open = runningCycle(ref.read(cyclesProvider).value ?? const []);
    final isSalary = _kind == EntryKind.income &&
        ref.read(categoriesProvider(CategoryKind.income)).value?.where((c) => c.id == _categoryId).firstOrNull?.name ==
            'Salary';
    final offerCycle = !_editing && isSalary && (open == null || _when.isAfter(open.startAt.add(const Duration(days: 7))));
    final at = _when;

    context.pop();
    messenger.showSnackBar(offerCycle
        ? SnackBar(
            content: Text('Saved ${Money.format(amount)}. Salary’s in: start a new cycle?'),
            duration: const Duration(seconds: 8),
            persist: false,
            action: SnackBarAction(
              label: 'Start cycle',
              onPressed: () => startCycleWithUndo(cycleRepo, messenger, at),
            ),
          )
        : SnackBar(
            content: Text(_editing ? 'Entry updated' : 'Saved ${Money.format(amount)}'),
            duration: const Duration(seconds: 2),
          ));
  }

  /// Runs [change]; if it hits a balanced cycle, offers to unlock it and
  /// tries once more. Returns whether the change went through.
  Future<bool> _whileUnlocked(Future<void> Function() change) async {
    try {
      await change();
      return true;
    } on CycleLockedException catch (e) {
      if (!mounted || !await offerUnlock(context, ref.read(booksRepositoryProvider), e)) return false;
      await change();
      return true;
    }
  }

  /// Lets an entry count in the cycle before or after the one its time
  /// falls in, e.g. rent paid early from next cycle's money.
  Future<void> _pickCycle(List<Cycle> cycles) async {
    final natural = cycleAt(_when, cycles);
    // The cycles either side of the entry's time, whether it falls in a
    // cycle or in a gap between them.
    final before = cycles.where((c) => c != natural && !c.startAt.isAfter(_when)).lastOrNull;
    final after = cycles.where((c) => c.startAt.isAfter(_when)).firstOrNull;
    final outside = outsideCyclesLabel(_when, cycles);
    final options = <Cycle?>[
      ?before,
      natural, // null here means "in no cycle"
      ?after,
    ];
    final picked = await showModalBottomSheet<(Cycle?,)>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Which cycle does this count in?')),
            for (final c in options)
              ListTile(
                leading: Icon(
                  (c?.id == (_cycleId ?? natural?.id)) ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                ),
                title: Text(c == null ? outside : cycleLabel(c)),
                subtitle: c == natural ? const Text('By its date') : null,
                // A one-item record, so "picked nothing" (null) differs from
                // "picked the before-cycles period" ((null,)).
                onTap: () => Navigator.pop(context, (c,)),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    final (c,) = picked;
    setState(() => _cycleId = (c == null || c.id == natural?.id) ? null : c.id);
  }

  Future<void> _delete() async {
    final repo = ref.read(entryRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final id = widget.entryId!;
    if (!await _whileUnlocked(() => repo.delete(id)) || !mounted) return;
    context.pop();
    // No "are you sure?" dialog: deleting is instant and undoable instead.
    messenger.showSnackBar(SnackBar(
      content: const Text('Entry deleted'),
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: () => repo.restore(id)),
    ));
  }

  Widget _cycleRow(List<Cycle> cycles) {
    final pinned = cycles.where((c) => c.id == _cycleId).firstOrNull;
    final shown = pinned ?? cycleAt(_when, cycles);
    final label = shown == null ? outsideCyclesLabel(_when, cycles) : cycleLabel(shown);
    return Align(
      child: TextButton.icon(
        onPressed: () => _pickCycle(cycles),
        icon: Icon(pinned != null ? Icons.push_pin_outlined : Icons.loop, size: 18),
        label: Text('Counts in: $label${pinned != null ? ' (moved)' : ''}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final cats = _kind == EntryKind.transfer
        ? const <Category>[]
        : ref.watch(categoriesProvider(_kind == EntryKind.income ? CategoryKind.income : CategoryKind.expense)).value ??
            const <Category>[];

    Account? acc(String? id) => accounts.where((a) => a.account.id == id).firstOrNull?.account;
    final category = cats.where((c) => c.id == _categoryId).firstOrNull;
    final cycles = ref.watch(cyclesProvider).value ?? const <Cycle>[];
    final money = context.money;
    final kindColor = switch (_kind) {
      EntryKind.income => money.income,
      EntryKind.expense => money.expense,
      _ => money.transfer,
    };
    final t = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Text(_editing ? 'Edit entry' : 'New entry'),
        actions: [
          if (_editing)
            IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete),
          TextButton.icon(
            onPressed: _saving || _loading ? null : _save,
            icon: const Icon(Icons.check),
            label: const Text('SAVE'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  // Catches keyboard presses anywhere on the screen that
                  // nothing else (like the note field) used.
                  child: Focus(
                    focusNode: _keysFocus,
                    autofocus: true,
                    onKeyEvent: _onHardwareKey,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<EntryKind>(
                            segments: const [
                              ButtonSegment(value: EntryKind.income, label: Text('Income')),
                              ButtonSegment(value: EntryKind.expense, label: Text('Expense')),
                              ButtonSegment(value: EntryKind.transfer, label: Text('Transfer')),
                            ],
                            selected: {_kind},
                            onSelectionChanged: (s) => _setKind(s.first),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _PickerField(
                                  label: _kind == EntryKind.transfer ? 'From' : 'Account',
                                  value: acc(_accountId)?.name,
                                  placeholder: 'Account',
                                  leading: acc(_accountId) != null
                                      ? AccountAvatar(acc(_accountId)!, radius: 12)
                                      : const Icon(Icons.account_balance_wallet_outlined),
                                  onTap: () async {
                                    final id = await pickAccount(context,
                                        accounts: accounts,
                                        title: _kind == EntryKind.transfer ? 'Move money from' : 'Account');
                                    if (id != null) setState(() => _accountId = id);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _kind == EntryKind.transfer
                                    ? _PickerField(
                                        label: 'To',
                                        value: acc(_toAccountId)?.name,
                                        placeholder: 'Account',
                                        leading: acc(_toAccountId) != null
                                            ? AccountAvatar(acc(_toAccountId)!, radius: 12)
                                            : const Icon(Icons.account_balance_wallet_outlined),
                                        onTap: () async {
                                          final id = await pickAccount(context,
                                              accounts: accounts, title: 'Move money to', exclude: _accountId);
                                          if (id != null) setState(() => _toAccountId = id);
                                        },
                                      )
                                    : _PickerField(
                                        label: 'Category',
                                        value: category?.name,
                                        placeholder: 'Category',
                                        leading: category != null
                                            ? CircleAvatar(
                                                radius: 12,
                                                backgroundColor: Color(category.colorValue),
                                                foregroundColor: Colors.white,
                                                child: Icon(iconFor(category.iconKey), size: 14),
                                              )
                                            : const Icon(Icons.sell_outlined),
                                        onTap: () async {
                                          final id = await pickCategory(context, categories: cats);
                                          if (id != null) setState(() => _categoryId = id);
                                        },
                                      ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _note,
                            maxLength: 120,
                            maxLines: 2,
                            minLines: 1,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _keysFocus.requestFocus(),
                            decoration: const InputDecoration(
                              hintText: 'Add notes',
                              border: OutlineInputBorder(),
                              counterText: '',
                            ),
                          ),
                          if (cycles.isNotEmpty) _cycleRow(cycles) else const SizedBox(height: 12),
                          _AmountDisplay(calc: _calc, color: kindColor, onBackspace: () => _onKey(const BackspaceKey()),
                              onClear: () => setState(_calc.clear)),
                          SizedBox(
                            height: 22,
                            child: _error == null
                                ? null
                                : Text(_error!, style: TextStyle(color: t.colorScheme.error), textAlign: TextAlign.center),
                          ),
                          Expanded(child: Keypad(onKey: _onKey)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextButton.icon(
                                    onPressed: _pickDate,
                                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                                    label: Text(fmtDate(_when))),
                              ),
                              const SizedBox(height: 24, child: VerticalDivider()),
                              Expanded(
                                child: TextButton.icon(
                                    onPressed: _pickTime,
                                    icon: const Icon(Icons.schedule, size: 18),
                                    label: Text(fmtTime(_when))),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _PickerField extends StatelessWidget {
  const _PickerField({required this.label, required this.value, required this.placeholder, required this.leading, required this.onTap});

  final String label;
  final String? value;
  final String placeholder;
  final Widget leading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, textAlign: TextAlign.center, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              leading,
              const SizedBox(width: 8),
              Flexible(child: Text(value ?? placeholder, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ],
    );
  }
}

class _AmountDisplay extends StatelessWidget {
  const _AmountDisplay({required this.calc, required this.color, required this.onBackspace, required this.onClear});

  final Calculator calc;
  final Color color;
  final VoidCallback onBackspace;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final v = calc.evaluate();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      decoration: BoxDecoration(
        border: Border.all(color: t.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(calc.pretty,
                      key: const Key('amount'),
                      style: t.textTheme.displaySmall?.copyWith(color: color, fontWeight: FontWeight.w300)),
                ),
                if (calc.hasOperator)
                  Text(v == null ? '= ?' : '= ${Money.format(v)}',
                      style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          GestureDetector(
            onLongPress: onClear,
            child: IconButton(
              tooltip: 'Delete (hold to clear)',
              onPressed: onBackspace,
              icon: const Icon(Icons.backspace_outlined),
            ),
          ),
        ],
      ),
    );
  }
}
