import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:everyday_mo/core/money.dart';
import 'package:everyday_mo/data/backup/backup.dart';
import 'package:everyday_mo/data/backup/legacy_import.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/ledger.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// The fixture is a real backup from the original EveryDay Mo: its "Load
/// sample data" was run in a browser and the backup taken. The expected
/// balances are the ones the original app displayed for that same data.
final fixture = File('test/fixtures/legacy_sample_backup.json').readAsStringSync();
final expected = jsonDecode(File('test/fixtures/legacy_sample_expected.json').readAsStringSync()) as Map;
final old = jsonDecode(fixture) as Map<String, dynamic>;
final now = DateTime(2026, 12, 4, 9);

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<Map<String, int>> balances() async =>
      {for (final a in await AccountRepository(db).watchWithBalances().first) a.account.name: a.balance};

  test('account balances match what the old app showed', () async {
    await LegacyImport.run(db, fixture, now: now);
    final b = await balances();
    for (final MapEntry(key: name, value: shown) in (expected['balances'] as Map).entries) {
      expect(Money.format(b[name]!).replaceAll('.00', ''), shown, reason: name);
    }
  });

  test('goals, holdings and debts become accounts with the old amounts', () async {
    await LegacyImport.run(db, fixture, now: now);
    final b = await balances();
    final p = old['p'] as Map;
    final txs = [for (final v in (old['m'] as Map).values) ...(v as List).cast<Map>()];
    int k(num v) => (v * 100).round();

    for (final g in (p['goals'] as List).cast<Map>()) {
      final saved = txs.where((t) => t['t'] == 'save' && t['g'] == g['id']).fold<int>(0, (s, t) => s + k(t['a'] as num));
      expect(b['Savings: ${g['name']}'], k(g['start'] as num) + saved, reason: '${g['name']}');
    }
    // A holding ends at the value last typed in the old app.
    final accounts = await db.select(db.accounts).get();
    for (final h in (p['inv'] as List).cast<Map>()) {
      expect(b[h['name']], k(h['value'] as num), reason: '${h['name']}');
      // ...and keeps its type ("Money market", "Stocks (NGX)"…).
      expect(accounts.firstWhere((a) => a.name == h['name']).investmentType, h['kind']);
    }
    // A debt's balance is minus what's still owed (the old app's "Debt left").
    for (final d in (p['debts'] as List).cast<Map>()) {
      final repaid = txs.where((t) => t['db'] == d['id']).fold<int>(0, (s, t) => s + k(t['a'] as num));
      final left = k(d['amount'] as num) + k((d['extra'] ?? 0) as num) - k(d['paid0'] as num) - repaid;
      expect(b[d['name']], -left, reason: '${d['name']}');
    }
    // IOUs: Ada was lent 20k and paid back 10k.
    expect(b['Lent: Ada'], 1000000);
    expect(b['Lent: Chidi'], 5000000);
    expect(b['Borrowed: My sister'], -3000000);
  });

  test('savings, investments, repayments and transfers are not income or spending', () async {
    final r = await LegacyImport.run(db, fixture, now: now);
    final txs = [for (final v in (old['m'] as Map).values) ...(v as List).cast<Map>()];
    int sum(bool Function(Map) f) => txs.where(f).fold(0, (s, t) => s + ((t['a'] as num) * 100).round());

    final l = computeLedger(
      accounts: await db.select(db.accounts).get(),
      entries: await db.select(db.entries).get(),
    );
    // Income = old "in" entries except Transfer in; spending = old "out"
    // entries except Transfer out and Debt repayment.
    expect(l.income, sum((t) => t['t'] == 'in' && t['c'] != 'Transfer in'));
    expect(l.spent, sum((t) => t['t'] == 'out' && t['c'] != 'Transfer out' && t['c'] != 'Debt repayment'));
    expect(r.transfersPaired, 5);
    expect(r.transfersToOutside, 0);
    expect(r.entries, txs.length - 5 + 3 + 1); // pairs joined; 3 IOUs + 1 repayment added
  });

  test('payday-25 mode becomes one cycle per month; standing budgets go to the current cycle', () async {
    final r = await LegacyImport.run(db, fixture, now: now);
    final cycles = await CycleRepository(db).watchAll().first;
    expect(cycles.map((c) => (c.startAt.month, c.startAt.day)), [(6, 25), (7, 25), (8, 25), (9, 25), (10, 25), (11, 25)]);
    expect(cycles.last.endAt, isNull);
    expect(cycles.first.endAt, cycles[1].startAt);
    expect(r.cycles, 6);

    final budgets = await db.select(db.budgets).get();
    expect(budgets.map((b) => b.periodKey).toSet(), {'cycle:${cycles.last.id}'});
    expect(budgets, hasLength(7)); // "Debt repayment" is a transfer now
    expect(r.budgets, 7);
  });

  test('importing the same backup twice adds nothing the second time', () async {
    await LegacyImport.run(db, fixture, now: now);
    final first = await Backup.export(db, now: now);
    final again = await LegacyImport.run(db, fixture, now: now);
    expect((again.accounts, again.entries, again.cycles, again.budgets), (0, 0, 0, 0));
    expect(await Backup.export(db, now: now), first);
  });

  test('entries without an account use the old starting balance', () async {
    final text = jsonEncode({
      'p': {'cur': 'NGN', 'openCash': 50000, 'openDate': '2026-11-01', 'accts': [], 'cycle': {'mode': 'month'}},
      'm': {
        '2026-11': [
          {'id': 'a', 'd': '2026-11-02', 't': 'in', 'c': 'Salary', 'a': 100000},
          {'id': 'b', 'd': '2026-11-03', 't': 'out', 'c': 'Pet food', 'a': 1234.5},
          {'id': 'c', 'd': '2026-11-04', 't': 'out', 'c': 'Transfer out', 'a': 1000},
        ],
      },
    });
    final r = await LegacyImport.run(db, text, now: now);
    final b = await balances();
    expect(b['Main (imported)'], 5000000 + 10000000 - 123450 - 100000);
    expect(b['Outside accounts (imported)'], 100000);
    expect(r.transfersToOutside, 1);
    // A category the new app didn't have is created.
    expect((await db.select(db.categories).get()).map((c) => c.name), contains('Pet food'));
  });

  test('not an old backup: refused, nothing changes', () async {
    expect(LegacyImport.looksLike(fixture), isTrue);
    expect(LegacyImport.looksLike(await Backup.export(db)), isFalse);
    expect(() => LegacyImport.run(db, '{"format":"x"}'), throwsA(isA<BackupException>()));
    expect(await db.select(db.accounts).get(), isEmpty);
  });
}
