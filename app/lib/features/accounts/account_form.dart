import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/institutions.dart';
import '../../core/money.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/books_repository.dart';
import '../books/unlock.dart';
import 'account_style.dart';

/// Opens the add/edit account form as a bottom sheet. [initialKind] picks
/// the type for a new account (e.g. investment, from the Investments page).
Future<void> showAccountForm(
  BuildContext context, {
  Account? existing,
  AccountKind? initialKind,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true, // lets the sheet grow and move up with the keyboard
  showDragHandle: true,
  builder: (_) => AccountForm(existing: existing, initialKind: initialKind),
);

class AccountForm extends ConsumerStatefulWidget {
  const AccountForm({super.key, this.existing, this.initialKind});
  final Account? existing;
  final AccountKind? initialKind;

  @override
  ConsumerState<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<AccountForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _balance;
  late final TextEditingController _goal;

  /// For a new investment: what it's worth now, if not what was put in.
  final _worth = TextEditingController();

  /// Investments pick a platform (or type their own) instead of a bank.
  late final TextEditingController _platform;
  String? _type;

  /// Off: recorded, but not counted in the total, books or Records.
  bool _inTotal = true;

  bool get _isInvestment => _kind == AccountKind.investment;
  DateTime? _goalDue;
  String? _institution;
  AccountKind _kind = AccountKind.bank;
  late int _color;

  /// Null means "right now": the most accurate starting point, because every
  /// entry you add from here on counts towards the balance.
  DateTime? _asOf;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final a = widget.existing;
    _name = TextEditingController(text: a?.name ?? '');
    _institution = a?.institution;
    _platform = TextEditingController(text: a?.institution ?? '');
    _type = a?.investmentType;
    _inTotal = a?.countInTotal ?? true;
    _kind = a?.kind ?? widget.initialKind ?? AccountKind.bank;
    final opening = a?.openingBalance ?? 0;
    // Debts are stored negative (you owe it) but typed as a positive amount.
    final shown = _kind.isDebt ? -opening : opening;
    _balance = TextEditingController(
      text: a == null
          ? ''
          : (shown / 100).toStringAsFixed(shown % 100 == 0 ? 0 : 2),
    );
    _asOf = a?.openingAt;
    final g = a?.goalTarget;
    _goal = TextEditingController(
      text: g == null ? '' : (g / 100).toStringAsFixed(g % 100 == 0 ? 0 : 2),
    );
    _goalDue = a?.goalDueAt;
    _color =
        a?.colorValue ??
        accountColors[DateTime.now().millisecond % accountColors.length];
  }

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    _goal.dispose();
    _worth.dispose();
    _platform.dispose();
    super.dispose();
  }

  Future<void> _pickAsOf() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _asOf ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      helpText: 'Balance at the start of',
    );
    if (d != null) setState(() => _asOf = startOfDay(d));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final typed = Money.parse(_balance.text) ?? 0;
    final opening = switch (_kind) {
      AccountKind.debt => -typed.abs(),
      AccountKind.lent => typed.abs(),
      _ => typed,
    };
    // Only savings and investment accounts carry a goal.
    final canHaveGoal =
        _kind == AccountKind.savings || _kind == AccountKind.investment;
    final goal = canHaveGoal ? Money.parse(_goal.text) : null;
    final goalTarget = goal != null && goal > 0 ? goal : null;
    final goalDue = goalTarget == null ? null : _goalDue;
    final repo = ref.read(accountRepositoryProvider);
    final rawInst = _isInvestment ? _platform.text : _institution;
    final inst = (rawInst?.trim().isEmpty ?? true) ? null : rawInst!.trim();
    // An investment can go by its platform alone ("Bamboo").
    final name = _name.text.trim().isEmpty && _isInvestment
        ? (inst ?? '')
        : _name.text.trim();
    final type = _isInvestment ? _type : null;

    if (_isEdit) {
      final changes = AccountsCompanion(
        name: Value(name),
        kind: Value(_kind),
        institution: Value(inst),
        openingBalance: Value(opening),
        openingAt: Value(_asOf ?? widget.existing!.openingAt),
        colorValue: Value(_color),
        goalTarget: Value(goalTarget),
        goalDueAt: Value(goalDue),
        investmentType: Value(type),
        countInTotal: Value(_inTotal),
      );
      try {
        await repo.update(widget.existing!.id, changes);
      } on BooksLockedException catch (e) {
        final books = ref.read(booksRepositoryProvider);
        final ok = mounted && await offerUnlockAll(context, books, e);
        if (!ok) return;
        await repo.update(widget.existing!.id, changes);
      }
    } else {
      final created = await repo.create(
        name: name,
        kind: _kind,
        institution: inst,
        openingBalance: opening,
        openingAt: _asOf ?? DateTime.now(),
        colorValue: _color,
        goalTarget: goalTarget,
        goalDueAt: goalDue,
        investmentType: type,
        countInTotal: _inTotal,
      );
      // Worth more (or less) than was put in: the difference is a gain or
      // loss from day one, so "put in" stays what you actually paid.
      final worth = _kind == AccountKind.investment
          ? Money.parse(_worth.text)
          : null;
      if (worth != null && worth >= 0 && worth != opening) {
        final inv = ref.read(investmentRepositoryProvider);
        try {
          await inv.updateValue(created.id, worth);
        } on CycleLockedException catch (e) {
          if (mounted &&
              await offerUnlock(
                context,
                ref.read(booksRepositoryProvider),
                e,
              )) {
            await inv.updateValue(created.id, worth);
          }
        }
      }
    }
    if (mounted) Navigator.pop(context);
  }

  /// Platform (the original app's list, or your own) and type, for
  /// investments.
  List<Widget> _investmentFields(ThemeData t) {
    // Platforms you've typed before come back as choices.
    final used = (ref.watch(accountsProvider).value ?? const [])
        .map((a) => a.account)
        .where((a) => a.kind == AccountKind.investment && a.institution != null)
        .map((a) => a.institution!);
    final platforms = {...investmentPlatforms, ...used}.toList();
    return [
      DropdownMenu<String>(
        controller: _platform,
        expandedInsets: EdgeInsets.zero,
        // Editable: pick from the list, or type a platform that isn't in it.
        requestFocusOnTap: true,
        enableFilter: true,
        label: const Text('Platform'),
        menuHeight: 320,
        hintText: 'Choose or type a platform',
        helperText: 'Not in the list? Type its name.',
        dropdownMenuEntries: [
          for (final p in platforms) DropdownMenuEntry(value: p, label: p),
        ],
      ),
      const SizedBox(height: 12),
      DropdownMenu<String>(
        initialSelection: _type,
        expandedInsets: EdgeInsets.zero,
        label: const Text('Investment type'),
        menuHeight: 320,
        onSelected: (v) => setState(() => _type = v),
        dropdownMenuEntries: [
          for (final k in investmentTypes)
            DropdownMenuEntry(value: k, label: k),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return Padding(
      // Push the form above the on-screen keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEdit
                    ? 'Edit account'
                    : (_isInvestment ? 'Add an investment' : 'Add an account'),
                style: t.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              if (_isInvestment)
                ..._investmentFields(t)
              else
                Autocomplete<String>(
                  initialValue: TextEditingValue(text: _institution ?? ''),
                  optionsBuilder: (v) {
                    final q = v.text.toLowerCase();
                    if (q.isEmpty) return const Iterable.empty();
                    return institutions.keys.where(
                      (n) => n.toLowerCase().contains(q),
                    );
                  },
                  onSelected: (n) => setState(() {
                    _institution = n;
                    _kind = institutions[n] ?? _kind;
                    if (_name.text.trim().isEmpty) _name.text = n;
                  }),
                  fieldViewBuilder: (context, controller, focus, onSubmit) =>
                      TextField(
                        controller: controller,
                        focusNode: focus,
                        onChanged: (v) => _institution = v,
                        decoration: InputDecoration(
                          labelText: 'Bank or app (optional)',
                          hintText: _kind == AccountKind.investment
                              ? 'e.g. Bamboo, Risevest, Meristem'
                              : 'e.g. Access Bank, OPay, PiggyVest',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: _isInvestment ? 'Name (optional)' : 'Account name',
                  hintText: _isInvestment
                      ? 'e.g. US stocks. Leave empty to use the platform'
                      : 'e.g. Access Salary',
                  border: const OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) &&
                        !(_isInvestment && _platform.text.trim().isNotEmpty)
                    ? (_isInvestment
                          ? 'Choose a platform or type a name'
                          : 'Give the account a name')
                    : null,
              ),
              const SizedBox(height: 4),
              Text('Type', style: t.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in AccountKind.values)
                    ChoiceChip(
                      avatar: Icon(k.icon, size: 18),
                      label: Text(k.label),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _balance,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: switch (_kind) {
                    AccountKind.debt => 'Amount you owe',
                    AccountKind.lent => 'Amount owed to you',
                    AccountKind.investment when !_isEdit => 'Amount you put in',
                    _ => 'Current balance',
                  },
                  hintText: '0',
                  prefixText: Money.prefix,
                  helperText: _kind.moneyHint,
                  helperMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty || Money.parse(v) != null)
                    ? null
                    : 'Enter a number',
              ),
              if (_kind == AccountKind.investment && !_isEdit) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _worth,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'What it’s worth now (optional)',
                    hintText: 'Same as what you put in',
                    helperText: 'From your investment app. The difference is saved as a gain or loss.',
                    helperMaxLines: 2,
                    prefixText: Money.prefix,
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null ||
                          v.trim().isEmpty ||
                          (Money.parse(v) ?? -1) >= 0)
                      ? null
                      : 'Enter a number',
                ),
              ],
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(
                  _asOf == null
                      ? 'Balance as of right now'
                      : 'Balance at the start of ${fmtDate(_asOf!)}',
                ),
                subtitle: const Text(
                  'Entries from this point on are added to it',
                ),
                trailing: TextButton(
                  onPressed: _pickAsOf,
                  child: const Text('Change'),
                ),
              ),
              if (_kind == AccountKind.savings ||
                  _kind == AccountKind.investment) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: _goal,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  // Not const: the prefix follows the currency setting.
                  decoration: InputDecoration(
                    labelText: 'Saving towards a goal? (optional)',
                    hintText: 'e.g. 1,800,000 for next year’s rent',
                    prefixText: Money.prefix,
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty || Money.parse(v) != null)
                      ? null
                      : 'Enter a number',
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.flag_outlined),
                  title: Text(
                    _goalDue == null
                        ? 'No target date'
                        : 'Reach it by ${fmtDate(_goalDue!)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_goalDue != null)
                        IconButton(
                          tooltip: 'Clear date',
                          onPressed: () => setState(() => _goalDue = null),
                          icon: const Icon(Icons.close),
                        ),
                      TextButton(
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate:
                                _goalDue ??
                                DateTime.now().add(const Duration(days: 180)),
                            firstDate: DateTime.now(),
                            lastDate: DateTime(2100),
                            helpText: 'Reach the goal by',
                          );
                          if (d != null) setState(() => _goalDue = d);
                        },
                        child: Text(_goalDue == null ? 'Set date' : 'Change'),
                      ),
                    ],
                  ),
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _inTotal,
                onChanged: (v) => setState(() => _inTotal = v),
                title: const Text('Count in total'),
                subtitle: Text(
                  _inTotal
                      ? 'Part of your total, the books, Records and Analysis.'
                      : 'Recorded here, but left out of your total, the books, '
                            'Records and Analysis. Transfers to and from your '
                            'other accounts still show.',
                ),
              ),
              const SizedBox(height: 8),
              Text('Colour', style: t.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: [
                  for (final c in accountColors)
                    Semantics(
                      label: 'Colour',
                      selected: _color == c,
                      button: true,
                      child: GestureDetector(
                        onTap: () => setState(() => _color = c),
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: Color(c),
                          child: _color == c
                              ? const Icon(
                                  Icons.check,
                                  size: 18,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _save,
                child: Text(_isEdit ? 'Save changes' : 'Add account'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
