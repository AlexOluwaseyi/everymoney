import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/db/app_database.dart';
import '../../data/ledger.dart';
import '../../data/providers.dart';
import '../../data/repositories/books_repository.dart';
import '../accounts/account_style.dart';

/// "Balance the books": type each account's real balance, see the
/// differences, and save them as balance-check adjustments. For a cycle that
/// has ended, this also locks it.
class BalanceBooksScreen extends ConsumerStatefulWidget {
  const BalanceBooksScreen({super.key, this.cycleId});

  /// Null: check balances as of right now.
  final String? cycleId;

  @override
  ConsumerState<BalanceBooksScreen> createState() => _BalanceBooksScreenState();
}

class _BalanceBooksScreenState extends ConsumerState<BalanceBooksScreen> {
  final _controllers = <String, TextEditingController>{};
  bool _saving = false;

  /// Fixed when the screen opens: if "now" moved on every rebuild, the
  /// expected balances would be recomputed (and could shift) while typing.
  DateTime? _at;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(String id) => _controllers.putIfAbsent(id, () {
        final c = TextEditingController();
        c.addListener(() => setState(() {}));
        return c;
      });

  /// What was typed, in kobo, as the stored balance (debts are negative).
  /// Null when the box is empty: "same as the records".
  int? _actual(Account a) {
    final v = Money.parse(_controllers[a.id]?.text ?? '');
    if (v == null) return null;
    return a.kind.isDebt ? -v.abs() : v;
  }

  Future<void> _save(Cycle? cycle, List<AccountLedger> rows) async {
    setState(() => _saving = true);
    // `key: ?value` leaves the entry out when the value is null (empty box).
    final actual = {for (final r in rows) r.account.id: ?_actual(r.account)};
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref.read(booksRepositoryProvider).balanceBooks(cycle: cycle, actual: actual);
    if (!mounted) return;
    context.pop();
    final adj = result.adjustments == 0
        ? 'Everything matched.'
        : '${result.adjustments} balance check${result.adjustments == 1 ? '' : 's'} added.';
    messenger.showSnackBar(SnackBar(content: Text(result.locked ? 'Books balanced and locked. $adj' : adj)));
  }

  @override
  Widget build(BuildContext context) {
    final cycles = ref.watch(cyclesProvider).value;
    if (cycles == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final cycle = cycles.where((c) => c.id == widget.cycleId).firstOrNull;
    _at ??= BooksRepository.checkTime(cycle);
    final at = _at!;
    final ledger = ref.watch(ledgerProvider((cycleId: null, start: null, end: at))).value;
    final t = Theme.of(context);
    final money = context.money;
    final closed = cycle?.endAt != null;

    if (cycle?.reconciledAt != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Balance the books')),
        body: Center(child: Text('The books for ${cycleLabel(cycle!)} are already balanced.')),
      );
    }

    final rows = ledger?.accounts.where((a) => !a.account.archived || a.cf != 0).toList() ?? const <AccountLedger>[];
    var differences = 0, net = 0;
    for (final r in rows) {
      final v = _actual(r.account);
      if (v != null && v != r.cf) {
        differences++;
        net += v - r.cf;
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Balance the books')),
      body: ledger == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Text(
                  closed
                      ? 'What did each account really hold when ${cycleLabel(cycle!)} ended '
                          '(${fmtDate(at)}, ${fmtTime(at)})? Check your bank app’s balance at that time.'
                      : 'What does each account hold right now? Open each bank app and type the balance it shows.',
                  style: t.textTheme.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text('Leave a box empty if it matches.',
                    style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 12),
                for (final r in rows) _AccountCheck(row: r, controller: _controller(r.account.id), actual: _actual(r.account)),
                const SizedBox(height: 8),
                Card(
                  color: t.colorScheme.surfaceContainerHigh,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      differences == 0
                          ? (closed
                              ? 'No differences. Saving marks this cycle as balanced and locks it.'
                              : 'No differences.')
                          : '$differences difference${differences == 1 ? '' : 's'}, '
                              '${Money.format(net, signed: true)} in total. Each one is recorded as a balance check'
                              '${closed ? ', and the cycle is locked.' : '.'}',
                      style: TextStyle(color: differences == 0 ? null : (net < 0 ? money.expense : money.income)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _saving ? null : () => _save(cycle, rows),
                  child: Text(closed ? 'Balance the books' : 'Save balance checks'),
                ),
              ],
            ),
    );
  }
}

class _AccountCheck extends StatelessWidget {
  const _AccountCheck({required this.row, required this.controller, required this.actual});
  final AccountLedger row;
  final TextEditingController controller;
  final int? actual;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final money = context.money;
    final a = row.account;
    final isDebt = a.kind.isDebt;
    final isLent = a.kind == AccountKind.lent;
    final diff = actual == null ? 0 : actual! - row.cf;

    final (String status, Color? color) = actual == null
        ? ('', null)
        : diff == 0
            ? ('✓ Matches', money.income)
            : diff < 0
                ? ('${Money.format(-diff)} ${isDebt ? 'more owed' : isLent ? 'less owed to you' : 'unrecorded spending'}',
                    money.expense)
                : ('${Money.format(diff)} ${isDebt ? 'less owed' : isLent ? 'more owed to you' : 'more than recorded'}',
                    money.income);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AccountAvatar(a, radius: 16),
                const SizedBox(width: 12),
                Expanded(child: Text(a.name, style: t.textTheme.titleSmall)),
                Text('Records: ${Money.format(isDebt ? -row.cf : row.cf)}', style: t.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: isDebt
                    ? 'Amount you really owe'
                    : isLent
                        ? 'Amount really owed to you'
                        : 'Real balance',
                hintText: (isDebt ? -row.cf : row.cf).abs() == 0 ? '0' : Money.format(isDebt ? -row.cf : row.cf),
                prefixText: Money.prefix,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(status, style: t.textTheme.bodySmall?.copyWith(color: color)),
              ),
          ],
        ),
      ),
    );
  }
}
