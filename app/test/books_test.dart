import 'package:drift/native.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/books_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late BooksRepository books;
  late EntryRepository entries;
  late CycleRepository cycles;
  late Account access, opay;
  late String food;

  final oct25 = DateTime(2026, 10, 25, 9), nov25 = DateTime(2026, 11, 25, 9);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    books = BooksRepository(db);
    entries = EntryRepository(db);
    cycles = CycleRepository(db);
    final accounts = AccountRepository(db);
    access = await accounts.create(name: 'Access', kind: AccountKind.bank, openingBalance: 10000000, openingAt: DateTime(2026, 10), colorValue: 0);
    opay = await accounts.create(name: 'Opay', kind: AccountKind.wallet, openingBalance: 2000000, openingAt: DateTime(2026, 10), colorValue: 0);
    food = (await (db.select(db.categories)..where((c) => c.name.equals('Food & groceries'))).getSingle()).id;
    await cycles.startNew(oct25);
    await entries.save(EntryDraft(kind: EntryKind.expense, amount: 500000, accountId: access.id, categoryId: food, occurredAt: DateTime(2026, 11, 2)));
    await cycles.startNew(nov25);
  });
  tearDown(() => db.close());

  Future<Cycle> closed() async => (await cycles.watchAll().first).first;
  Future<Map<String, int>> balances() async =>
      {for (final a in await AccountRepository(db).watchWithBalances().first) a.account.name: a.balance};

  test('differences become adjustments inside the cycle, which is then locked', () async {
    final c = await closed();
    // Records say Access 95,000 at the end of the cycle; really 90,800.
    // Opay matches (20,000).
    final r = await books.balanceBooks(cycle: c, actual: {access.id: 9080000, opay.id: 2000000});
    expect(r.adjustments, 1);
    expect(r.locked, isTrue);

    final adj = (await entries.watch().first).where((v) => v.entry.kind.isAdjustment).single.entry;
    expect(adj.kind, EntryKind.adjustmentOut);
    expect(adj.amount, 420000);
    expect(adj.occurredAt, nov25.subtract(const Duration(seconds: 1)));
    expect(adj.note, contains('unrecorded spending'));

    expect((await closed()).reconciledAt, isNotNull);
    expect((await balances())['Access'], 9080000);
  });

  test('more money than recorded becomes an adjustment in', () async {
    await books.balanceBooks(cycle: await closed(), actual: {opay.id: 2150000});
    final adj = (await entries.watch().first).where((v) => v.entry.kind.isAdjustment).single.entry;
    expect(adj.kind, EntryKind.adjustmentIn);
    expect(adj.amount, 150000);
  });

  test('a locked cycle refuses entry changes until unlocked', () async {
    final c = await closed();
    await books.balanceBooks(cycle: c, actual: {});
    final inside = DateTime(2026, 11, 10);
    final draft = EntryDraft(kind: EntryKind.expense, amount: 100, accountId: access.id, categoryId: food, occurredAt: inside);

    expect(() => entries.save(draft), throwsA(isA<CycleLockedException>()));
    // Moving an existing entry *into* the locked cycle is refused too.
    final id = await entries.save(EntryDraft(kind: EntryKind.expense, amount: 100, accountId: access.id, categoryId: food, occurredAt: DateTime.now()));
    expect(() => entries.save(EntryDraft(id: id, kind: EntryKind.expense, amount: 100, accountId: access.id, categoryId: food, occurredAt: inside)),
        throwsA(isA<CycleLockedException>()));
    // So is deleting an entry inside it.
    final nov2 = (await entries.watch().first).firstWhere((v) => v.entry.occurredAt == DateTime(2026, 11, 2)).entry.id;
    expect(() => entries.delete(nov2), throwsA(isA<CycleLockedException>()));
    // And moving or removing its boundaries.
    final open = (await cycles.watchAll().first).last;
    expect(() => cycles.moveStart(open.id, DateTime(2026, 11, 20)), throwsA(isA<CycleException>()));
    expect(() => cycles.remove(open.id), throwsA(isA<CycleException>()));

    await books.unlock(c.id);
    await entries.save(draft);
    await entries.delete(nov2);
  });

  test('checking the open cycle adds adjustments now but locks nothing', () async {
    final open = (await cycles.watchAll().first).last;
    final r = await books.balanceBooks(cycle: open, actual: {opay.id: 1900000});
    expect(r.adjustments, 1);
    expect(r.locked, isFalse);
    expect((await cycles.watchAll().first).last.reconciledAt, isNull);
    expect((await balances())['Opay'], 1900000);
  });

  test('matching balances add nothing', () async {
    final r = await books.balanceBooks(cycle: await closed(), actual: {access.id: 9500000, opay.id: 2000000});
    expect(r.adjustments, 0);
  });
}
