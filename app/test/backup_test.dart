import 'dart:convert';

import 'package:drift/drift.dart' show TableInfo;
import 'package:drift/native.dart';
import 'package:everyday_mo/data/backup/backup.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/budget_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase a, b;
  setUp(() {
    a = AppDatabase(NativeDatabase.memory());
    b = AppDatabase(NativeDatabase.memory());
  });
  tearDown(() async {
    await a.close();
    await b.close();
  });

  Future<void> fill(AppDatabase db) async {
    final access = await AccountRepository(db).create(
        name: 'Access', kind: AccountKind.bank, openingBalance: 1310000, openingAt: DateTime(2026, 10), colorValue: 1);
    final piggy = await AccountRepository(db).create(
        name: 'PiggyVest', kind: AccountKind.savings, openingBalance: 0, openingAt: DateTime(2026, 10), colorValue: 2);
    final cycle = await CycleRepository(db).startNew(DateTime(2026, 10, 25, 9));
    final food = (await (db.select(db.categories)..where((c) => c.name.equals('Food & groceries'))).getSingle()).id;
    final e = EntryRepository(db);
    await e.save(EntryDraft(kind: EntryKind.expense, amount: 210000, accountId: access.id, categoryId: food,
        occurredAt: DateTime(2026, 11, 2, 13, 5), note: 'Bread & beans'));
    await e.save(EntryDraft(kind: EntryKind.transfer, amount: 5000000, accountId: access.id, toAccountId: piggy.id,
        occurredAt: DateTime(2026, 11, 3)));
    final gone = await e.save(EntryDraft(kind: EntryKind.expense, amount: 1, accountId: access.id, categoryId: food,
        occurredAt: DateTime(2026, 11, 4)));
    await e.delete(gone);
    await BudgetRepository(db).setLimit(categoryId: food, periodKey: 'cycle:$cycle', limit: 2000000);
  }

  Future<Map<String, int>> balances(AppDatabase db) async =>
      {for (final x in await AccountRepository(db).watchWithBalances().first) x.account.name: x.balance};

  test('export then restore gives back the same data, exactly', () async {
    await fill(a);
    final text = await Backup.export(a);
    await Backup.restore(b, text);

    // Every table matches row for row, including the deleted entry.
    for (final (ta, tb) in <(TableInfo, TableInfo)>[
      (a.accounts, b.accounts), (a.categories, b.categories), (a.cycles, b.cycles),
      (a.entries, b.entries), (a.budgets, b.budgets), (a.prefs, b.prefs),
    ]) {
      expect(await b.select(tb).get(), await a.select(ta).get(), reason: ta.actualTableName);
    }
    expect(await balances(b), await balances(a));
    // Exporting the restored copy gives the same file (apart from the time).
    String body(String s) => jsonEncode((jsonDecode(s) as Map)..remove('exportedAt'));
    expect(body(await Backup.export(b)), body(text));
  });

  test('restore replaces what was there', () async {
    await AccountRepository(b).create(name: 'Old', kind: AccountKind.cash, openingBalance: 5, openingAt: DateTime(2026), colorValue: 0);
    await fill(a);
    await Backup.restore(b, await Backup.export(a));
    expect((await balances(b)).keys, unorderedEquals(['Access', 'PiggyVest']));
  });

  test('summary counts live rows only', () async {
    await fill(a);
    final s = Backup.summarize(await Backup.export(a, now: DateTime(2026, 12, 4)));
    expect((s.accounts, s.entries, s.cycles), (2, 2, 1));
    expect(s.exportedAt, DateTime(2026, 12, 4));
  });

  test('bad files are refused and nothing changes', () async {
    await fill(b);
    final before = await balances(b);
    expect(() => Backup.restore(b, 'not json'), throwsA(isA<BackupException>()));
    expect(() => Backup.restore(b, '{"p":{},"m":{}}'), throwsA(isA<BackupException>()));
    // A backup with a broken row: the transaction rolls back.
    final broken = jsonDecode(await Backup.export(a)) as Map<String, dynamic>;
    (broken['tables'] as Map)['entries'] = [
      {'id': 'x', 'kind': 'expense', 'amount': 5, 'accountId': 'missing'},
    ];
    await expectLater(Backup.restore(b, jsonEncode(broken)), throwsA(isA<BackupException>()));
    expect(await balances(b), before);
  });

  test('a backup from a newer app version is refused', () async {
    final newer = jsonDecode(await Backup.export(a)) as Map<String, dynamic>..['schemaVersion'] = 99;
    expect(() => Backup.restore(b, jsonEncode(newer)), throwsA(isA<BackupException>()));
  });
}
