import 'package:drift/drift.dart' show Value;
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

final t0 = DateTime(2026, 10, 1);
var _n = 0;

Account acct(String id, {int opening = 0, DateTime? openedAt, AccountKind kind = AccountKind.bank}) => Account(
    id: id,
    name: id,
    kind: kind,
    openingBalance: opening,
    openingAt: openedAt ?? t0,
    colorValue: 0,
    archived: false, countInTotal: true,
    sortOrder: 0,
    createdAt: t0,
    updatedAt: t0);

Entry entry(EntryKind kind, int amount, String account, DateTime at, {String? to}) => Entry(
    id: 'e${_n++}',
    kind: kind,
    amount: amount,
    accountId: account,
    toAccountId: to,
    occurredAt: at,
    note: '',
    createdAt: at,
    updatedAt: at);

void main() {
  final access = acct('access', opening: 100000);
  final piggy = acct('piggy', kind: AccountKind.savings);
  final entries = [
    entry(EntryKind.income, 650000, 'access', DateTime(2026, 10, 25, 9)),
    entry(EntryKind.expense, 2100, 'access', DateTime(2026, 10, 20)),
    entry(EntryKind.transfer, 150000, 'access', DateTime(2026, 10, 26), to: 'piggy'),
    entry(EntryKind.expense, 5000, 'access', DateTime(2026, 11, 3)),
    entry(EntryKind.adjustmentOut, 4200, 'access', DateTime(2026, 11, 24)),
  ];
  final oct25 = DateTime(2026, 10, 25, 9), nov25 = DateTime(2026, 11, 25, 9);

  test('b/f, flows and c/f for a cycle, per account and total', () {
    final l = computeLedger(accounts: [access, piggy], entries: entries, start: oct25, end: nov25);
    final a = l.accounts.firstWhere((x) => x.account.id == 'access');
    final p = l.accounts.firstWhere((x) => x.account.id == 'piggy');

    expect(a.bf, 100000 - 2100); // the Oct 20 expense was before the cycle
    expect(a.moneyIn, 650000);
    expect(a.moneyOut, 150000 + 5000 + 4200);
    expect(p.bf, 0);
    expect(p.cf, 150000);

    expect(l.income, 650000);
    expect(l.spent, 5000);
    expect(l.adjustmentsNet, -4200);
    // The transfer to PiggyVest moves money; it doesn't change the total.
    expect(l.cf, l.cfFromFlows);
    expect(l.cf, 97900 + 650000 - 5000 - 4200);
  });

  test("each period's c/f is the next period's b/f", () {
    final cuts = [null, DateTime(2026, 10, 10), oct25, DateTime(2026, 11, 1), nov25, null];
    for (var i = 0; i < cuts.length - 2; i++) {
      final a = computeLedger(accounts: [access, piggy], entries: entries, start: cuts[i], end: cuts[i + 1]);
      final b = computeLedger(accounts: [access, piggy], entries: entries, start: cuts[i + 1], end: cuts[i + 2]);
      expect(a.cf, b.bf, reason: 'boundary ${cuts[i + 1]}');
      for (final x in a.accounts) {
        expect(x.cf, b.accounts.firstWhere((y) => y.account.id == x.account.id).bf);
      }
    }
  });

  test('c/f with no end equals the live account balance rule', () {
    final l = computeLedger(accounts: [access, piggy], entries: entries);
    // Opening + everything from the opening time on.
    expect(l.accounts.first.cf, 100000 + 650000 - 2100 - 150000 - 5000 - 4200);
  });

  test('an account opened mid-cycle: entries before its opening are inside it', () {
    final opay = acct('opay', opening: 30000, openedAt: DateTime(2026, 11, 10));
    final es = [
      entry(EntryKind.expense, 1000, 'opay', DateTime(2026, 11, 5)), // already in the 30,000
      entry(EntryKind.expense, 2000, 'opay', DateTime(2026, 11, 12)),
    ];
    final l = computeLedger(accounts: [opay], entries: es, start: oct25, end: nov25);
    final o = l.accounts.single;
    // Worked backwards: it held 31,000 before the Nov 5 expense.
    expect(o.bf, 31000);
    expect(o.moneyOut, 3000);
    expect(o.cf, 28000); // = 30,000 opening − 2,000 after opening
  });

  test('deleted entries are ignored; debts count as negative', () {
    final loan = acct('loan', opening: -900000, kind: AccountKind.debt);
    final repay = entry(EntryKind.transfer, 60000, 'access', DateTime(2026, 11, 1), to: 'loan');
    final gone = entry(EntryKind.expense, 99999, 'access', DateTime(2026, 11, 2));
    final l = computeLedger(
      accounts: [access, loan],
      entries: [repay, gone.copyWith(deletedAt: Value(DateTime(2026, 11, 3)))],
      start: oct25,
      end: nov25,
    );
    expect(l.accounts.firstWhere((x) => x.account.id == 'loan').cf, -840000);
    expect(l.bf, 100000 - 900000);
    expect(l.cf, l.bf); // repaying a loan doesn't change what you're worth
  });
}
