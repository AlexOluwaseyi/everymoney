import 'package:drift/native.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late AccountRepository accounts;
  late EntryRepository entries;
  late String food, salary;

  final opened = DateTime(2026, 10, 1, 9);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    accounts = AccountRepository(db);
    entries = EntryRepository(db);
    Future<String> cat(String n) async =>
        (await (db.select(db.categories)..where((c) => c.name.equals(n))).getSingle()).id;
    food = await cat('Food & groceries');
    salary = await cat('Salary');
  });
  tearDown(() => db.close());

  Future<Account> account(String name, {int opening = 0, AccountKind kind = AccountKind.bank}) =>
      accounts.create(name: name, kind: kind, openingBalance: opening, openingAt: opened, colorValue: 0);

  Future<Map<String, int>> balances() async =>
      {for (final a in await accounts.watchWithBalances().first) a.account.name: a.balance};

  test('income adds, expense subtracts, transfer moves between accounts', () async {
    final access = await account('Access', opening: 1000000);
    final opay = await account('Opay');
    await entries.save(EntryDraft(kind: EntryKind.income, amount: 15000000, accountId: access.id, categoryId: salary, occurredAt: DateTime(2026, 10, 4)));
    await entries.save(EntryDraft(kind: EntryKind.expense, amount: 210000, accountId: access.id, categoryId: food, occurredAt: DateTime(2026, 10, 13)));
    await entries.save(EntryDraft(kind: EntryKind.transfer, amount: 3000000, accountId: access.id, toAccountId: opay.id, occurredAt: DateTime(2026, 10, 5)));

    expect(await balances(), {
      'Access': 1000000 + 15000000 - 210000 - 3000000,
      'Opay': 3000000,
    });
  });

  test('saving to PiggyVest is a transfer: total wealth unchanged, no spending', () async {
    final access = await account('Access', opening: 20000000);
    final piggy = await account('PiggyVest', kind: AccountKind.savings);
    await entries.save(EntryDraft(kind: EntryKind.transfer, amount: 15000000, accountId: access.id, toAccountId: piggy.id, occurredAt: DateTime(2026, 10, 4)));

    final b = await balances();
    expect(b['Access']! + b['PiggyVest']!, 20000000);
    final views = await entries.watch().first;
    expect(PeriodTotals.of(views).expense, 0);
  });

  test('entries before the opening time are already in the opening balance', () async {
    final access = await account('Access', opening: 500000);
    // Same day as opening, but earlier in the morning: not counted.
    await entries.save(EntryDraft(kind: EntryKind.expense, amount: 100000, accountId: access.id, categoryId: food, occurredAt: DateTime(2026, 10, 1, 8)));
    // Same day, later: counted. (The old app ignored all same-day entries.)
    await entries.save(EntryDraft(kind: EntryKind.expense, amount: 20000, accountId: access.id, categoryId: food, occurredAt: DateTime(2026, 10, 1, 18)));
    expect((await balances())['Access'], 480000);
  });

  test('deleted entries stop counting and can be restored', () async {
    final access = await account('Access');
    final id = await entries.save(EntryDraft(kind: EntryKind.income, amount: 5000, accountId: access.id, categoryId: salary, occurredAt: DateTime(2026, 10, 2)));
    await entries.delete(id);
    expect((await balances())['Access'], 0);
    expect(await entries.watch().first, isEmpty);
    await entries.restore(id);
    expect((await balances())['Access'], 5000);
  });

  test('editing an entry replaces it rather than adding another', () async {
    final access = await account('Access');
    final id = await entries.save(EntryDraft(kind: EntryKind.expense, amount: 5000, accountId: access.id, categoryId: food, occurredAt: DateTime(2026, 10, 2)));
    await entries.save(EntryDraft(id: id, kind: EntryKind.income, amount: 7000, accountId: access.id, categoryId: salary, occurredAt: DateTime(2026, 10, 2)));
    expect(await entries.watch().first, hasLength(1));
    expect((await balances())['Access'], 7000);
  });

  test('invalid drafts are rejected', () async {
    final a = await account('Access');
    expect(() => entries.save(EntryDraft(kind: EntryKind.transfer, amount: 100, accountId: a.id, toAccountId: a.id, occurredAt: DateTime(2026))), throwsArgumentError);
    expect(() => entries.save(EntryDraft(kind: EntryKind.expense, amount: 100, accountId: a.id, occurredAt: DateTime(2026))), throwsArgumentError);
    expect(() => entries.save(EntryDraft(kind: EntryKind.expense, amount: 0, accountId: a.id, categoryId: food, occurredAt: DateTime(2026))), throwsArgumentError);
  });

  test('watch filters by date range and by account (both sides of a transfer)', () async {
    final access = await account('Access');
    final opay = await account('Opay');
    await entries.save(EntryDraft(kind: EntryKind.expense, amount: 100, accountId: opay.id, categoryId: food, occurredAt: DateTime(2026, 9, 30)));
    await entries.save(EntryDraft(kind: EntryKind.transfer, amount: 200, accountId: opay.id, toAccountId: access.id, occurredAt: DateTime(2026, 10, 5)));
    await entries.save(EntryDraft(kind: EntryKind.expense, amount: 300, accountId: opay.id, categoryId: food, occurredAt: DateTime(2026, 11, 1)));

    final oct = await entries.watch(from: DateTime(2026, 10), to: DateTime(2026, 11)).first;
    expect(oct.map((v) => v.entry.amount), [200]);
    expect(oct.single.toAccount?.name, 'Access');

    final forAccess = await entries.watch(accountId: access.id).first;
    expect(forAccess.single.signedAmount(accountId: access.id), 200);
    expect(forAccess.single.signedAmount(accountId: opay.id), -200);
  });

  test('accounts with entries are detected; archived accounts sort last', () async {
    final a = await account('Access');
    final b = await account('Cash');
    expect(await accounts.hasEntries(a.id), isFalse);
    await entries.save(EntryDraft(kind: EntryKind.expense, amount: 100, accountId: a.id, categoryId: food, occurredAt: DateTime(2026, 10, 2)));
    expect(await accounts.hasEntries(a.id), isTrue);

    await accounts.setArchived(a.id, true);
    final list = await accounts.watchWithBalances().first;
    expect(list.map((x) => x.account.name), ['Cash', 'Access']);

    await accounts.delete(b.id);
    expect((await accounts.watchWithBalances().first).map((x) => x.account.name), ['Access']);
  });
}
