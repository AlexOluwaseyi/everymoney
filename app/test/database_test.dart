import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/repositories/category_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  // A fresh in-memory database for every test: fast, and nothing leaks
  // between tests.
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('first launch seeds categories and settings', () async {
    final cats = await db.select(db.categories).get();
    expect(cats.where((c) => c.kind == CategoryKind.income), hasLength(7));
    expect(cats.where((c) => c.kind == CategoryKind.expense), hasLength(13));
    // Savings is a transfer, never a spending category.
    expect(cats.map((c) => c.name), isNot(contains('Savings')));

    final prefs = {for (final p in await db.select(db.prefs).get()) p.key: p.value};
    expect(prefs, {'currency': 'NGN', 'expectedPayday': '25'});
  });

  test('rows get a UUID and timestamps automatically', () async {
    final a = await db.into(db.accounts).insertReturning(AccountsCompanion.insert(
          name: 'Access',
          kind: AccountKind.bank,
          openingAt: DateTime(2026, 10, 1),
          colorValue: 0xFF7C3AED,
        ));
    expect(a.id, hasLength(36));
    expect(a.deletedAt, isNull);
    expect(a.openingBalance, 0);
  });

  test('entry amounts must be positive', () async {
    final a = await db.into(db.accounts).insertReturning(AccountsCompanion.insert(
          name: 'Opay', kind: AccountKind.wallet, openingAt: DateTime(2026), colorValue: 0,
        ));
    expect(
      () => db.into(db.entries).insert(EntriesCompanion.insert(
            kind: EntryKind.expense, amount: 0, accountId: a.id, occurredAt: DateTime(2026),
          )),
      throwsA(isA<SqliteException>()),
    );
  });

  test('foreign keys are enforced', () async {
    expect(
      () => db.into(db.entries).insert(EntriesCompanion.insert(
            kind: EntryKind.expense, amount: 100, accountId: 'no-such-account', occurredAt: DateTime(2026),
          )),
      throwsA(isA<SqliteException>()),
    );
  });

  test('repository stream filters by kind and hides archived', () async {
    final repo = CategoryRepository(db);
    final food = await (db.select(db.categories)..where((c) => c.name.equals('Food & groceries'))).getSingle();
    await (db.update(db.categories)..where((c) => c.id.equals(food.id)))
        .write(const CategoriesCompanion(archived: Value(true)));

    final expense = await repo.watchAll(kind: CategoryKind.expense).first;
    expect(expense, hasLength(12));
    expect(expense.map((c) => c.name), isNot(contains('Food & groceries')));
  });
}
