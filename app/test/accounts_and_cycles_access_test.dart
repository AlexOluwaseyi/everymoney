import 'dart:io';

import 'package:drift/native.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> oneAccount(AppDatabase db) => AccountRepository(db)
    .create(name: 'Access', kind: AccountKind.bank, openingBalance: 1000000, openingAt: DateTime(2026), colorValue: 0);

/// Adds an account of [kind] through the form (must be on the Accounts tab).
Future<void> addKind(WidgetTester tester, String name, String kindLabel, String amountLabel, String amount) async {
  await tester.tap(find.text('Add new account'));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Account name'), name);
  await tester.tap(find.widgetWithText(ChoiceChip, kindLabel));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, amountLabel), amount);
  final save = find.widgetWithText(FilledButton, 'Add account');
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await settleWithDb(tester);
}

void main() {
  testWidgets('+ on Accounts with no account opens the add-account form, not the editor', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);

    await tester.tap(find.byTooltip('Add entry'));
    await settleWithDb(tester);

    expect(find.text('New entry'), findsNothing);
    expect(find.text('Add an account'), findsOneWidget);
    expect(find.textContaining('Add an account first'), findsOneWidget);
  });

  testWidgets('a cycle can be started from any tab via the app bar', (tester) async {
    await pumpApp(tester, seed: oneAccount);
    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);

    await tester.tap(find.text('No cycle'));
    await tester.pumpAndSettle();
    expect(find.text('Pay cycle'), findsOneWidget);
    await tester.tap(find.text('Start my first cycle'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Start cycle'));
    await settleWithDb(tester);
    expect(find.text('Day 1'), findsOneWidget);
    // Let the "New cycle started · Undo" snackbar time out.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // The sheet now offers to end it and start the next.
    await tester.tap(find.text('Day 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Since '), findsOneWidget);
    expect(find.text('End it & start the next'), findsOneWidget);
    await tester.tap(find.text('See all cycles'));
    await settleWithDb(tester);
    expect(find.text('Cycles'), findsWidgets);
  });

  testWidgets('a cycle can be ended without starting another, and undone', (tester) async {
    await pumpApp(tester, seed: (db) async {
      await oneAccount(db);
      await CycleRepository(db).startNew(DateTime.now().subtract(const Duration(days: 10)));
    });
    expect(find.text('Day 11'), findsOneWidget);

    await tester.tap(find.text('Day 11'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End it, start nothing yet'));
    await tester.pumpAndSettle();
    expect(find.text('End this cycle'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'End cycle'));
    await settleWithDb(tester);

    // Records moves to the time since, and offers to start a cycle.
    expect(find.text('No cycle'), findsOneWidget); // the app-bar button
    expect(find.text('No cycle running'), findsOneWidget);
    expect(find.text('Start new cycle'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await settleWithDb(tester);
    expect(find.text('Day 11'), findsOneWidget);
    expect(find.text('No cycle running'), findsNothing);
  });

  testWidgets('debts and loans you gave are kept apart and counted the right way', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);

    await addAccount(tester, 'Access', '10000');
    await addKind(tester, 'Tunde', 'Loan · owed to you', 'Amount owed to you', '5000');
    await addKind(tester, 'Renmoney', 'Debt · you owe', 'Amount you owe', '2000');

    // Section headers plus the totals card's labels.
    expect(find.text('Owed to you'), findsNWidgets(2));
    expect(find.text('You owe'), findsNWidgets(2));
    // 10,000 + 5,000 owed to you − 2,000 you owe.
    expect(find.text('₦13,000.00'), findsOneWidget);
    expect(find.text('₦5,000.00'), findsWidgets);
    expect(find.textContaining('2,000.00'), findsWidgets);
  });

  test('upgrading from v1 turns old "loan" accounts into debts', () async {
    final dir = await Directory.systemTemp.createTemp('everyday_mo_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    // Make a v1 database holding an account of the old kind.
    var db = AppDatabase(NativeDatabase(file));
    await AccountRepository(db)
        .create(name: 'Renmoney', kind: AccountKind.bank, openingBalance: -500000, openingAt: DateTime(2026), colorValue: 0);
    await db.customStatement("UPDATE accounts SET kind = 'loan'");
    await db.customStatement('PRAGMA user_version = 1');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final acc = await db.select(db.accounts).getSingle();
    expect(acc.kind, AccountKind.debt);
    expect(acc.openingBalance, -500000);
  });
}
