import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/import/statement_parser.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/books_repository.dart';

class _Review {
  _Review(this.row, {required this.duplicate}) : selected = !duplicate && row.hint == RowHint.none;
  final ParsedRow row;
  final bool duplicate;
  bool selected;
}

/// Paste bank alerts or open a CSV statement, check what was read, then add
/// the rows you want as entries in one account.
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  final _alerts = TextEditingController();
  String? _accountId;
  List<_Review> _rows = const [];
  String? _message;
  bool _saving = false;

  @override
  void dispose() {
    _alerts.dispose();
    super.dispose();
  }

  /// Flags rows that look already recorded: same account, same day, same
  /// amount, same direction. Those start unticked.
  Future<void> _review(List<ParsedRow> parsed, String source) async {
    if (_accountId == null) {
      setState(() => _message = 'Choose the account these are from first.');
      return;
    }
    final existing = await ref.read(entryRepositoryProvider).watch(accountId: _accountId).first;
    bool dup(ParsedRow r) => existing.any((v) =>
        sameDay(v.entry.occurredAt, r.date) &&
        v.entry.amount == r.amount &&
        v.signedAmount(accountId: _accountId) > 0 == r.isIncome);
    setState(() {
      _rows = [for (final r in parsed) _Review(r, duplicate: dup(r))];
      _message = parsed.isEmpty
          ? 'Nothing could be read from $source. For a statement, export it as CSV from your bank’s app or website.'
          : 'Found ${parsed.length} in $source. Check them, untick anything you don’t want, then add them.';
    });
  }

  Future<void> _pickCsv() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'txt']);
    if (files.isEmpty) return;
    final text = utf8.decode(await files.first.readAsBytes(), allowMalformed: true);
    await _review(StatementParser.parseCsv(text), files.first.name);
  }

  Future<void> _add(List<Category> income, List<Category> expense) async {
    setState(() => _saving = true);
    final repo = ref.read(entryRepositoryProvider);
    String? catId(ParsedRow r) {
      final list = r.isIncome ? income : expense;
      return (list.where((c) => c.name == r.categoryName).firstOrNull ??
              list.where((c) => c.name == (r.isIncome ? 'Other income' : 'Miscellaneous')).firstOrNull ??
              list.firstOrNull)
          ?.id;
    }

    var added = 0, locked = 0;
    for (final x in _rows.where((x) => x.selected)) {
      final r = x.row;
      try {
        await repo.save(EntryDraft(
          kind: r.isIncome ? EntryKind.income : EntryKind.expense,
          amount: r.amount,
          accountId: _accountId!,
          categoryId: catId(r),
          // Statements give a day, not a time; noon keeps it clear of a cycle
          // that starts at midnight.
          occurredAt: r.date.add(const Duration(hours: 12)),
          note: r.description,
        ));
        added++;
      } on CycleLockedException {
        locked++;
      }
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _rows = const [];
      _alerts.clear();
      _message = 'Added $added entr${added == 1 ? 'y' : 'ies'}.'
          '${locked > 0 ? ' $locked fell in a cycle whose books are balanced, so they were left out; unlock it to add them.' : ''}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accounts = (ref.watch(accountsProvider).value ?? const []).where((a) => !a.account.archived).toList();
    final income = ref.watch(categoriesProvider(CategoryKind.income)).value ?? const <Category>[];
    final expense = ref.watch(categoriesProvider(CategoryKind.expense)).value ?? const <Category>[];
    final chosen = _rows.where((x) => x.selected).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Import from your bank')),
      body: ListView(
        // Top room for the dropdown's floating label.
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          DropdownMenu<String>(
            expandedInsets: EdgeInsets.zero,
            label: const Text('Which account are these from?'),
            initialSelection: _accountId,
            onSelected: (id) => setState(() => _accountId = id),
            dropdownMenuEntries: [
              for (final a in accounts) DropdownMenuEntry(value: a.account.id, label: a.account.name),
            ],
          ),
          if (accounts.isEmpty)
            TextButton(onPressed: () => context.go('/accounts?add=1'), child: const Text('Add an account first')),
          const SizedBox(height: 16),
          Text('Paste bank alerts', style: t.textTheme.titleSmall),
          const SizedBox(height: 6),
          TextField(
            controller: _alerts,
            minLines: 4,
            maxLines: 8,
            decoration: const InputDecoration(
              hintText: 'Acct:**1234\nAmt:NGN5,000.00 DR\nDesc:POS/SHOPRITE LEKKI\nDate:01-12-2026',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => _review(StatementParser.parseAlerts(_alerts.text), 'the alerts'),
                child: const Text('Read alerts'),
              ),
              OutlinedButton.icon(
                onPressed: _pickCsv,
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Open a CSV statement'),
              ),
            ],
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_message!, style: t.textTheme.bodyMedium),
            ),
          if (_rows.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final x in _rows) _ReviewTile(x, income: income, expense: expense, onChanged: () => setState(() {})),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: chosen == 0 || _saving ? null : () => _add(income, expense),
              child: Text('Add $chosen entr${chosen == 1 ? 'y' : 'ies'}'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile(this.x, {required this.income, required this.expense, required this.onChanged});
  final _Review x;
  final List<Category> income, expense;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final money = context.money;
    final r = x.row;
    final cats = r.isIncome ? income : expense;
    final note = switch (r.hint) {
      RowHint.savings => 'Looks like savings: record it as a transfer to your savings account instead.',
      RowHint.investment => 'Looks like an investment: record it as a transfer to that account instead.',
      RowHint.loanRepayment => 'Looks like a loan repayment: record it as a transfer to the debt account instead.',
      RowHint.none => null,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: x.selected,
              onChanged: (v) {
                x.selected = v ?? false;
                onChanged();
              },
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text(r.description, maxLines: 2, overflow: TextOverflow.ellipsis)),
                    Text(Money.format(r.isIncome ? r.amount : -r.amount, signed: true),
                        style: t.textTheme.titleSmall?.copyWith(color: r.isIncome ? money.income : money.expense)),
                  ]),
                  Text(fmtDate(r.date), style: t.textTheme.bodySmall),
                  const SizedBox(height: 6),
                  // Stacked, not side by side: category names can be long.
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(visualDensity: VisualDensity.compact),
                        segments: const [
                          ButtonSegment(value: false, label: Text('Expense')),
                          ButtonSegment(value: true, label: Text('Income')),
                        ],
                        selected: {r.isIncome},
                        onSelectionChanged: (s) {
                          r.isIncome = s.first;
                          r.categoryName = StatementParser.guess(r.description, isIncome: r.isIncome).$1;
                          onChanged();
                        },
                      ),
                      DropdownButton<String>(
                        value: cats.any((c) => c.name == r.categoryName) ? r.categoryName : null,
                        hint: const Text('Category'),
                        isDense: true,
                        isExpanded: true,
                        items: [for (final c in cats) DropdownMenuItem(value: c.name, child: Text(c.name))],
                        onChanged: (v) {
                          if (v != null) r.categoryName = v;
                          onChanged();
                        },
                      ),
                    ],
                  ),
                  if (x.duplicate)
                    Text('Possibly already recorded', style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.error)),
                  if (note != null) Text(note, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
