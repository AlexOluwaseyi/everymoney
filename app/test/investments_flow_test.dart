import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/investments.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:everyday_mo/features/investments/value_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final now = DateTime.now();
final longAgo = now.subtract(const Duration(days: 400));

Future<void> openInvestments(WidgetTester tester) async {
  await tester.tap(find.text('More'));
  await settleWithDb(tester);
  await tester.tap(find.text('Investments'));
  await settleWithDb(tester);
}

void main() {
  testWidgets('portfolio totals, per-holding figures, and the growth chart', (tester) async {
    await pumpApp(tester, seed: (db) async {
      final accounts = AccountRepository(db);
      final access = await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: longAgo, colorValue: 0);
      final bamboo = await accounts.create(
          name: 'Bamboo', kind: AccountKind.investment, openingBalance: 20000000, openingAt: longAgo, colorValue: 0);
      await accounts.create(
          name: 'T-bills', kind: AccountKind.investment, openingBalance: 10000000, openingAt: longAgo, colorValue: 0);
      await EntryRepository(db).save(EntryDraft(kind: EntryKind.transfer, amount: 30000000, accountId: access.id,
          toAccountId: bamboo.id, occurredAt: now.subtract(const Duration(days: 30))));
      await InvestmentRepository(db).updateValue(bamboo.id, 56500000, at: now.subtract(const Duration(days: 2)));
    });
    await openInvestments(tester);

    // 500k + 100k put in; 565k + 100k now.
    expect(find.textContaining('You put in ₦600,000.00; it is worth ₦665,000.00 now'), findsOneWidget);
    expect(find.textContaining('a gain of ₦65,000.00 (+10.8%)'), findsOneWidget);
    expect(find.text('+₦65,000.00 (+13.0%)'), findsOneWidget);
    expect(find.text('Update value'), findsNWidgets(2));
    expect(find.text('Top up'), findsNWidgets(2));

    // A holding opens inside More, with the chart of how it grew.
    await tester.tap(find.text('Bamboo'));
    await settleWithDb(tester);
    expect(find.text('How it has grown'), findsOneWidget);
    expect(find.byType(ValueChart), findsOneWidget);
    expect(find.textContaining('worth ₦565,000.00'), findsOneWidget);

    await tester.pageBack();
    await settleWithDb(tester);
    expect(find.text('All investments'), findsOneWidget);
  });

  testWidgets('Top up records money already paid outside, or moves it from an account', (tester) async {
    await pumpApp(tester, seed: (db) async {
      final accounts = AccountRepository(db);
      await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: longAgo, colorValue: 0);
      await accounts.create(
          name: 'Bamboo', kind: AccountKind.investment, openingBalance: 20000000, openingAt: longAgo, colorValue: 0);
    });
    await openInvestments(tester);

    // Outside the app is the default: nothing here goes down.
    await tester.tap(find.text('Top up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount you put in'), '50000');
    await tester.ensureVisible(find.text('Record top-up'));
    await tester.tap(find.text('Record top-up'));
    await settleWithDb(tester);
    expect(find.textContaining('You put in ₦250,000.00; it is worth ₦250,000.00 now'), findsOneWidget);

    // From an account: a transfer, so Access goes down.
    await tester.tap(find.text('Top up'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount you put in'), '30000');
    await tester.tap(find.byType(DropdownMenu<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Access (').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Record top-up'));
    await tester.tap(find.text('Record top-up'));
    await settleWithDb(tester);
    expect(find.textContaining('You put in ₦280,000.00'), findsOneWidget);

    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);
    expect(find.text('₦970,000.00'), findsWidgets);

    // A top-up opens its own form from the records, to fix or remove it.
    await tester.tap(find.text('Bamboo'));
    await settleWithDb(tester);
    await tester.scrollUntilVisible(find.text('Top-up'), 300, scrollable: find.byType(Scrollable).first);
    // The "Recorded top-up" message can still be over the list.
    ScaffoldMessenger.of(tester.element(find.text('Top-up'))).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Top-up'));
    await tester.pumpAndSettle();
    expect(find.text('Edit top-up of Bamboo'), findsOneWidget);
    await tester.ensureVisible(find.text('Remove this top-up'));
    await tester.tap(find.text('Remove this top-up'));
    await settleWithDb(tester);
    expect(find.text('Top-up removed'), findsOneWidget);
  });

  testWidgets('a holding takes a platform from the list or a custom one, and a type', (tester) async {
    await pumpApp(tester);
    await openInvestments(tester);
    await tester.tap(find.text('New holding'));
    await tester.pumpAndSettle();

    // A platform that isn't in the list, typed in.
    await tester.enterText(find.widgetWithText(TextField, 'Platform'), 'Afriex Invest');
    await tester.tap(find.widgetWithText(DropdownMenu<String>, 'Investment type'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(MenuItemButton, 'Crypto').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crypto').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount you put in'), '100000');
    await tester.ensureVisible(find.text('Add account'));
    await tester.tap(find.text('Add account'));
    await settleWithDb(tester);

    // No name given: it goes by the platform, with the type underneath.
    expect(find.text('Afriex Invest'), findsOneWidget);
    expect(find.text('Crypto'), findsOneWidget);

    // Next time, the custom platform is in the list.
    await tester.tap(find.text('New holding'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextField, 'Platform'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Platform'), 'Afr');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(MenuItemButton, 'Afriex Invest').hitTestable(), findsOneWidget);
  });

  testWidgets('a new holding worth more than was put in starts with a gain', (tester) async {
    await pumpApp(tester);
    await openInvestments(tester);
    expect(find.textContaining('No investments yet'), findsOneWidget);

    await tester.tap(find.text('New holding'));
    await tester.pumpAndSettle();
    expect(find.text('Amount you put in'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Name (optional)'), 'Risevest dollar fund');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount you put in'), '200000');
    await tester.enterText(find.widgetWithText(TextFormField, 'What it’s worth now (optional)'), '230000');
    await tester.ensureVisible(find.text('Add account'));
    await tester.tap(find.text('Add account'));
    await settleWithDb(tester);

    expect(find.text('Risevest dollar fund'), findsOneWidget);
    expect(find.text('+₦30,000.00 (+15.0%)'), findsOneWidget);
  });

  testWidgets('withdraw everything into an account and close it; what it made stays in the total', (tester) async {
    await pumpApp(tester, seed: (db) async {
      final accounts = AccountRepository(db);
      await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: longAgo, colorValue: 0);
      final bamboo = await accounts.create(
          name: 'Bamboo', kind: AccountKind.investment, openingBalance: 20000000, openingAt: longAgo, colorValue: 0);
      await InvestmentRepository(db).updateValue(bamboo.id, 25000000, at: now.subtract(const Duration(days: 1)));
    });
    await openInvestments(tester);
    await tester.tap(find.text('Withdraw'));
    await tester.pumpAndSettle();
    expect(find.text('Worth ₦250,000.00 by your records'), findsOneWidget);
    await tester.tap(find.text('Withdraw everything'));
    await tester.pump();
    await tester.tap(find.byType(DropdownMenu<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Access').hitTestable().first);
    await tester.pumpAndSettle();
    expect(find.text('Close this investment'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Withdraw'));
    await tester.tap(find.widgetWithText(FilledButton, 'Withdraw'));
    await settleWithDb(tester);

    expect(find.text('Closed'), findsOneWidget);
    expect(find.textContaining('took out ₦250,000.00'), findsOneWidget);
    expect(find.textContaining('a gain of ₦50,000.00 (+25.0%)'), findsOneWidget);
    expect(find.text('Taken out so far: ₦250,000.00 (counted in the gain)'), findsOneWidget);
    expect(find.text('Update value'), findsNothing); // closed: no actions but the menu

    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);
    expect(find.text('₦1,250,000.00'), findsWidgets);
  });

  testWidgets('delete an investment with its records, then undo', (tester) async {
    await pumpApp(tester, seed: (db) async {
      final accounts = AccountRepository(db);
      final access = await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: longAgo, colorValue: 0);
      final bamboo = await accounts.create(
          name: 'Bamboo', kind: AccountKind.investment, openingBalance: 0, openingAt: longAgo, colorValue: 0);
      await EntryRepository(db).save(EntryDraft(kind: EntryKind.transfer, amount: 30000000, accountId: access.id,
          toAccountId: bamboo.id, occurredAt: now.subtract(const Duration(days: 3))));
    });
    await openInvestments(tester);
    await tester.tap(find.byTooltip('More for Bamboo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('It has 1 record.'), findsOneWidget);
    await tester.tap(find.text('Delete everything'));
    await settleWithDb(tester);

    expect(find.text('Deleted Bamboo and its 1 record'), findsOneWidget);
    expect(find.textContaining('No investments yet'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settleWithDb(tester);
    expect(find.text('Bamboo'), findsOneWidget);
  });
}
