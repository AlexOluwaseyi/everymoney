import 'package:everyday_mo/data/analysis.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

final t = DateTime(2026, 11, 1);
var _n = 0;

Account acct(String name, AccountKind kind) => Account(
    id: name, name: name, kind: kind, openingBalance: 0, openingAt: t, colorValue: 0,
    archived: false, countInTotal: true, sortOrder: 0, createdAt: t, updatedAt: t);

Category cat(String name, CategoryKind kind) => Category(
    id: name, name: name, kind: kind, iconKey: '', colorValue: 0, archived: false, sortOrder: 0, createdAt: t, updatedAt: t);

EntryView v(EntryKind kind, int amount, Account from, {Account? to, Category? c}) => EntryView(
      entry: Entry(
          id: 'e${_n++}', kind: kind, amount: amount, accountId: from.id, toAccountId: to?.id,
          categoryId: c?.id, occurredAt: t, note: '', createdAt: t, updatedAt: t),
      account: from,
      toAccount: to,
      category: c,
    );

void main() {
  final access = acct('Access', AccountKind.bank);
  final opay = acct('Opay', AccountKind.wallet);
  final piggy = acct('PiggyVest', AccountKind.savings);
  final bamboo = acct('Bamboo', AccountKind.investment);
  final loan = acct('Car loan', AccountKind.debt);
  final salary = cat('Salary', CategoryKind.income);
  final food = cat('Food', CategoryKind.expense);
  final rent = cat('Rent', CategoryKind.expense);

  test('gaining: income minus spending, savings shown but not counted as spending', () {
    final verdict = verdictOf([
      v(EntryKind.income, 650000, access, c: salary),
      v(EntryKind.expense, 150000, access, c: rent),
      v(EntryKind.expense, 2100, opay, c: food),
      v(EntryKind.transfer, 150000, access, to: piggy),
      v(EntryKind.transfer, 30000, access, to: bamboo),
      v(EntryKind.transfer, 20000, piggy, to: opay), // took some savings back out
      v(EntryKind.transfer, 30000, access, to: opay), // everyday → everyday: not saving
      v(EntryKind.transfer, 60000, access, to: loan), // loan repayment: not saving
    ]);
    expect(verdict.net, 650000 - 150000 - 2100);
    expect(verdict.gaining, isTrue);
    expect(verdict.savedNet, 150000 + 30000 - 20000);
    expect(verdict.keptRate, closeTo(0.766, 0.001));
  });

  test('unrecorded spending from a balance check counts against you', () {
    final verdict = verdictOf([
      v(EntryKind.income, 1000, access, c: salary),
      v(EntryKind.expense, 900, access, c: food),
      v(EntryKind.adjustmentOut, 200, access),
    ]);
    expect(verdict.net, -100);
    expect(verdict.gaining, isFalse);
  });

  test('no income: no kept rate; nothing recorded: empty', () {
    expect(verdictOf([v(EntryKind.expense, 5, access, c: food)]).keptRate, isNull);
    expect(verdictOf([]).isEmpty, isTrue);
  });

  test('categories are ranked largest first, per kind', () {
    final ranked = rankCategories([
      v(EntryKind.expense, 2100, access, c: food),
      v(EntryKind.expense, 150000, access, c: rent),
      v(EntryKind.expense, 5000, opay, c: food),
      v(EntryKind.income, 650000, access, c: salary),
      v(EntryKind.transfer, 9999, access, to: piggy),
    ], EntryKind.expense);
    expect([for (final r in ranked) (r.category!.name, r.amount)], [('Rent', 150000), ('Food', 7100)]);
    expect(rankCategories([v(EntryKind.income, 650000, access, c: salary)], EntryKind.income).single.amount, 650000);
  });
}
