import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/plan.dart';
import 'package:flutter_test/flutter_test.dart';

final t = DateTime(2026, 11, 1);
var _n = 0;

Account acct(String name, AccountKind kind) => Account(
    id: name, name: name, kind: kind, openingBalance: 0, openingAt: t, colorValue: 0,
    archived: false, countInTotal: true, sortOrder: 0, createdAt: t, updatedAt: t);

EntryView v(EntryKind kind, int amount, Account from, {Account? to}) => EntryView(
      entry: Entry(id: 'e${_n++}', kind: kind, amount: amount, accountId: from.id, toAccountId: to?.id,
          occurredAt: t, note: '', createdAt: t, updatedAt: t),
      account: from,
      toAccount: to,
    );

void main() {
  final access = acct('Access', AccountKind.bank);
  final opay = acct('Opay', AccountKind.wallet);
  final piggy = acct('PiggyVest', AccountKind.savings);
  final car = acct('Car loan', AccountKind.debt);

  test('habits average finished periods, sorting transfers by where they go', () {
    final h = habitsOf([
      [
        v(EntryKind.income, 650000, access),
        v(EntryKind.expense, 400000, access),
        v(EntryKind.transfer, 50000, access, to: piggy),
        v(EntryKind.transfer, 60000, access, to: car),
        v(EntryKind.transfer, 30000, access, to: opay), // everyday → everyday: nothing
      ],
      [
        v(EntryKind.income, 700000, access),
        v(EntryKind.expense, 500000, opay),
        v(EntryKind.transfer, 70000, access, to: piggy),
        v(EntryKind.transfer, 20000, piggy, to: access), // took some back
        v(EntryKind.transfer, 60000, access, to: car),
      ],
    ]);
    expect((h.periods, h.income, h.spending, h.saving, h.debtRepayments), (2, 675000, 450000, 50000, 60000));
    expect(habitsOf([]).periods, 0);
  });

  test('the plan adds up, and says when you would be short', () {
    final p = buildPlan(cashNow: 100000, stillToSpend: 80000, income: 650000, spending: 500000, saving: 100000, debtRepayments: 90000);
    expect(p.lines.map((l) => l.amount), [100000, -80000, 650000, -500000, -100000, -90000]);
    expect(p.end, -20000);
    expect(p.short, isTrue);

    final ok = buildPlan(cashNow: 300000, stillToSpend: 0, income: 650000, spending: 500000, saving: 0, debtRepayments: 0);
    expect(ok.lines.map((l) => l.label), ['Cash you have now', 'Expected income', 'Planned spending']);
    expect((ok.end, ok.short, ok.tight), (450000, false, false));

    final tight = buildPlan(cashNow: 0, stillToSpend: 0, income: 650000, spending: 620000, saving: 0, debtRepayments: 0);
    expect(tight.tight, isTrue);
  });
}
