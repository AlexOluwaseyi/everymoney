import 'package:drift/native.dart';
import 'package:everyday_mo/data/analysis.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/investments.dart';
import 'package:everyday_mo/data/ledger.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/books_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late Account access, bamboo;
  final now = DateTime(2026, 12, 4, 10);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final accounts = AccountRepository(db);
    access = await accounts.create(
        name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: DateTime(2026, 10), colorValue: 0);
    bamboo = await accounts.create(
        name: 'Bamboo', kind: AccountKind.investment, openingBalance: 20000000, openingAt: DateTime(2026, 10), colorValue: 0);
    await EntryRepository(db).save(EntryDraft(
        kind: EntryKind.transfer, amount: 30000000, accountId: access.id, toAccountId: bamboo.id,
        occurredAt: DateTime(2026, 11, 1)));
  });
  tearDown(() => db.close());

  Future<int> balance(String name) async =>
      (await AccountRepository(db).watchWithBalances().first).firstWhere((a) => a.account.name == name).balance;
  Future<InvestmentSummary> summary() async => investmentSummary(
      bamboo, await balance('Bamboo'), await db.select(db.entries).get());

  test('updating the value records a gain; put-in stays what you moved in', () async {
    final diff = await InvestmentRepository(db).updateValue(bamboo.id, 56500000, at: now);
    expect(diff, 6500000);
    expect(await balance('Bamboo'), 56500000);
    final s = await summary();
    expect((s.putIn, s.value, s.gain), (50000000, 56500000, 6500000));
    expect(s.rate, closeTo(.13, .0001));
  });

  test('a fall records a loss; the same value again records nothing', () async {
    await InvestmentRepository(db).updateValue(bamboo.id, 45000000, at: now);
    expect((await db.select(db.entries).get()).where((e) => e.kind == EntryKind.loss).single.amount, 5000000);
    expect(await InvestmentRepository(db).updateValue(bamboo.id, 45000000, at: now.add(const Duration(hours: 1))), 0);
    expect((await summary()).gain, -5000000);
  });

  test('value changes are in the books but not in the gaining/losing verdict', () async {
    await InvestmentRepository(db).updateValue(bamboo.id, 56500000, at: now);
    final ledger = computeLedger(
        accounts: await db.select(db.accounts).get(), entries: await db.select(db.entries).get(), start: DateTime(2026, 12));
    expect(ledger.gains, 6500000);
    expect(ledger.cf, ledger.cfFromFlows);

    final views = await EntryRepository(db).watch(from: DateTime(2026, 12)).first;
    final v = verdictOf(views);
    expect(v.net, 0);
    expect(v.investmentChange, 6500000);
  });

  test('a value update inside a balanced cycle is refused', () async {
    final cycles = CycleRepository(db);
    await cycles.startNew(DateTime(2026, 11, 1));
    await cycles.startNew(DateTime(2026, 12, 1));
    final closed = (await cycles.watchAll().first).first;
    await BooksRepository(db).balanceBooks(cycle: closed, actual: {});
    expect(() => InvestmentRepository(db).updateValue(bamboo.id, 1, at: DateTime(2026, 11, 15)),
        throwsA(isA<CycleLockedException>()));
  });

  test('value history: top-ups move both lines, value updates only the value', () async {
    await InvestmentRepository(db).updateValue(bamboo.id, 56500000, at: now);
    // A withdrawal back to the bank after the update.
    await EntryRepository(db).save(EntryDraft(
        kind: EntryKind.transfer, amount: 6500000, accountId: bamboo.id, toAccountId: access.id,
        occurredAt: now.add(const Duration(days: 1))));

    final h = valueHistory(bamboo, await db.select(db.entries).get());
    expect([for (final p in h) (p.value, p.putIn)], [
      (20000000, 20000000), // opening
      (50000000, 50000000), // top-up of 300,000
      (56500000, 50000000), // worth more: only the value moves
      (50000000, 43500000), // took 65,000 out
    ]);
    expect(h.last.value, await balance('Bamboo'));
    final s = await summary();
    expect((s.putIn - s.takenOut, s.value), (h.last.putIn, h.last.value));
  });

  test('a top-up from outside raises put in and value, not income or any other account', () async {
    await EntryRepository(db).save(EntryDraft(
        kind: EntryKind.topUp, amount: 10000000, accountId: bamboo.id, occurredAt: now, note: 'Paid in Bamboo'));

    expect(await balance('Bamboo'), 60000000);
    expect(await balance('Access'), 70000000); // only the earlier transfer
    final s = await summary();
    expect((s.putIn, s.value, s.gain), (60000000, 60000000, 0));
    expect(valueHistory(bamboo, await db.select(db.entries).get()).last.putIn, 60000000);

    final ledger = computeLedger(
        accounts: await db.select(db.accounts).get(), entries: await db.select(db.entries).get(), start: DateTime(2026, 12));
    expect((ledger.income, ledger.topUps), (0, 10000000));
    expect(ledger.cf, ledger.cfFromFlows);

    final v = verdictOf(await EntryRepository(db).watch(from: DateTime(2026, 12)).first);
    expect((v.income, v.net, v.savedNet), (0, 0, 10000000));
  });

  group('withdrawing', () {
    // Bamboo: 500k put in, worth 565k.
    setUp(() => InvestmentRepository(db).updateValue(bamboo.id, 56500000, at: now));
    final later = now.add(const Duration(days: 1));

    test('part of it, to outside the app: the gain stays, nothing else moves', () async {
      expect(await InvestmentRepository(db).withdraw(bamboo.id, 10000000, at: later), 0);
      expect(await balance('Bamboo'), 46500000);
      expect(await balance('Access'), 70000000);
      final s = await summary();
      expect((s.putIn, s.takenOut, s.value, s.gain), (50000000, 10000000, 46500000, 6500000));

      final ledger = computeLedger(
          accounts: await db.select(db.accounts).get(), entries: await db.select(db.entries).get(), start: later);
      expect((ledger.withdrawals, ledger.income, ledger.spent), (10000000, 0, 0));
      expect(ledger.cf, ledger.cfFromFlows);
    });

    test('everything into an account: a transfer, and the gain is kept', () async {
      await InvestmentRepository(db).withdraw(bamboo.id, 56500000, at: later, toAccountId: access.id);
      expect(await balance('Bamboo'), 0);
      expect(await balance('Access'), 126500000);
      final s = await summary();
      expect((s.value, s.gain), (0, 6500000));
      expect(s.rate, closeTo(.13, .0001));
    });

    test('more than the records say: the difference is a gain first, never below zero', () async {
      expect(await InvestmentRepository(db).withdraw(bamboo.id, 60000000, at: later), 3500000);
      expect(await balance('Bamboo'), 0);
      expect((await summary()).gain, 10000000);
    });
  });

  group('deleting with records', () {
    test('removes the account and every record touching it; undo brings exactly those back', () async {
      await EntryRepository(db).save(EntryDraft(kind: EntryKind.topUp, amount: 100, accountId: bamboo.id, occurredAt: now));
      final accounts = AccountRepository(db);
      final at = await accounts.deleteWithRecords(bamboo.id);

      final live = await accounts.watchWithBalances().first;
      expect(live.map((a) => a.account.name), ['Access']);
      expect(live.single.balance, 100000000); // the transfer into Bamboo is gone too
      expect(await db.select(db.entries).get().then((l) => l.where((e) => e.deletedAt == null)), isEmpty);

      await accounts.restoreWithRecords(bamboo.id, at);
      expect(await balance('Bamboo'), 50000100);
      expect(await balance('Access'), 70000000);
    });

    test('is refused while it would change balanced books', () async {
      final cycles = CycleRepository(db);
      await cycles.startNew(DateTime(2026, 11, 1));
      await cycles.startNew(DateTime(2026, 12, 1));
      await BooksRepository(db).balanceBooks(cycle: (await cycles.watchAll().first).first, actual: {});
      expect(() => AccountRepository(db).deleteWithRecords(bamboo.id), throwsA(isA<BooksLockedException>()));
    });
  });
}
