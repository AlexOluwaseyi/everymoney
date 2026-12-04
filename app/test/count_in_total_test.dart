import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/investments.dart';
import 'package:everyday_mo/data/ledger.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  group('accounts left out of the total', () {
    late AppDatabase db;
    late Account access, bamboo;
    final start = DateTime(2026, 11, 25);

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      final accounts = AccountRepository(db);
      access = await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: DateTime(2026), colorValue: 0);
      bamboo = await accounts.create(
          name: 'Bamboo', kind: AccountKind.investment, openingBalance: 20000000, openingAt: DateTime(2026),
          colorValue: 0, countInTotal: false);
      final entries = EntryRepository(db);
      // Moved from the bank: shows, as money leaving the books.
      await entries.save(EntryDraft(kind: EntryKind.transfer, amount: 5000000, accountId: access.id,
          toAccountId: bamboo.id, occurredAt: DateTime(2026, 11, 28)));
      // Paid in the investment app, and a value update: neither shows.
      await entries.save(EntryDraft(
          kind: EntryKind.topUp, amount: 3000000, accountId: bamboo.id, occurredAt: DateTime(2026, 11, 29)));
      await InvestmentRepository(db).updateValue(bamboo.id, 30000000, at: DateTime(2026, 11, 30));
    });
    tearDown(() => db.close());

    test('the books leave them out; transfers to them are money moved out', () async {
      final all = await db.select(db.accounts).get();
      final ledger = computeLedger(
        accounts: [for (final a in all) if (a.countInTotal) a],
        entries: await db.select(db.entries).get(),
        start: start,
      );
      expect((ledger.bf, ledger.cf), (100000000, 95000000));
      expect((ledger.movedOut, ledger.topUps, ledger.gains), (5000000, 0, 0));
      expect(ledger.cf, ledger.cfFromFlows);
    });

    test('Records shows only the transfer', () async {
      final shown = await EntryRepository(db)
          .watchPeriod((cycleId: null, start: start, end: DateTime(2026, 12, 25)))
          .first;
      expect(shown.map((v) => v.entry.kind), [EntryKind.transfer]);
      // The investment's own page still has everything.
      expect(await EntryRepository(db).watch(accountId: bamboo.id).first, hasLength(3));
    });

    test('counting it again puts it back everywhere', () async {
      await AccountRepository(db).update(bamboo.id, const AccountsCompanion(countInTotal: Value(true)));
      final shown = await EntryRepository(db)
          .watchPeriod((cycleId: null, start: start, end: DateTime(2026, 12, 25)))
          .first;
      // Top-ups from outside stay off Records; the value change comes back.
      expect(shown.map((v) => v.entry.kind).toSet(), {EntryKind.transfer, EntryKind.gain});
    });

    test('reorder saves the order accounts are listed in', () async {
      await AccountRepository(db).reorder([bamboo.id, access.id]);
      final list = await AccountRepository(db).watchWithBalances().first;
      expect(list.map((a) => a.account.name), ['Bamboo', 'Access']);
    });
  });

  group('screens', () {
    final longAgo = DateTime.now().subtract(const Duration(days: 400));

    testWidgets('leave an account out of the total from the Accounts menu', (tester) async {
      await pumpApp(tester, seed: (db) async {
        final accounts = AccountRepository(db);
        await accounts.create(
            name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: longAgo, colorValue: 0);
        await accounts.create(
            name: 'Bamboo', kind: AccountKind.investment, openingBalance: 20000000, openingAt: longAgo, colorValue: 0);
      });
      await tester.tap(find.text('Accounts'));
      await settleWithDb(tester);
      expect(find.text('₦1,200,000.00'), findsWidgets);

      await tester.tap(find.byTooltip('More').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave out of total'));
      await settleWithDb(tester);

      expect(find.text('₦1,200,000.00'), findsNothing);
      expect(find.text('₦1,000,000.00'), findsWidgets);
      expect(find.text('Investment · not in total'), findsOneWidget);
      expect(find.ancestor(of: find.text('Bamboo'), matching: find.byType(Opacity)), findsOneWidget);
    });

    testWidgets('the More tab opens at its menu, not the last page opened from it', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('More'));
      await settleWithDb(tester);
      await tester.tap(find.text('Investments'));
      await settleWithDb(tester);
      expect(find.text('New holding'), findsOneWidget);

      await tester.tap(find.text('Accounts'));
      await settleWithDb(tester);
      await tester.tap(find.text('More'));
      await settleWithDb(tester);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('New holding'), findsNothing);
    });

    testWidgets('reorder accounts by dragging', (tester) async {
      await pumpApp(tester, seed: (db) async {
        final accounts = AccountRepository(db);
        for (final n in ['Access', 'OPay', 'Cash']) {
          await accounts.create(name: n, kind: AccountKind.bank, openingBalance: 0, openingAt: longAgo, colorValue: 0);
        }
      });
      await tester.tap(find.text('Accounts'));
      await settleWithDb(tester);
      await tester.tap(find.byTooltip('Reorder accounts'));
      await tester.pumpAndSettle();

      // Drag Cash above Access.
      final handle = find.byIcon(Icons.drag_handle).last; // Cash is last
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, -30));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      await settleWithDb(tester);
      await tester.tap(find.text('Done'));
      await settleWithDb(tester);

      double y(String name) => tester.getTopLeft(find.text(name).first).dy;
      expect(y('Cash') < y('Access'), isTrue);
    });

    testWidgets('Add investment on Accounts opens the investment form', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Accounts'));
      await settleWithDb(tester);
      await tester.tap(find.text('Add investment'));
      await tester.pumpAndSettle();
      expect(find.text('Add an investment'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Platform'), findsOneWidget);
    });
  });
}
