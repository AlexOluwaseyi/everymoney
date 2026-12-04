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

  testWidgets('Top up starts a transfer into the holding', (tester) async {
    await pumpApp(tester, seed: (db) async {
      final accounts = AccountRepository(db);
      await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: longAgo, colorValue: 0);
      await accounts.create(
          name: 'Bamboo', kind: AccountKind.investment, openingBalance: 20000000, openingAt: longAgo, colorValue: 0);
    });
    await openInvestments(tester);
    await tester.tap(find.text('Top up'));
    await settleWithDb(tester);

    await tapKey(tester, '5');
    await tapKey(tester, '0');
    await tapKey(tester, '0');
    await tapKey(tester, '0');
    await tapKey(tester, '0');
    await tester.tap(find.text('SAVE'));
    await settleWithDb(tester);

    expect(find.textContaining('You put in ₦250,000.00; it is worth ₦250,000.00 now'), findsOneWidget);
  });

  testWidgets('a new holding worth more than was put in starts with a gain', (tester) async {
    await pumpApp(tester);
    await openInvestments(tester);
    expect(find.textContaining('No investments yet'), findsOneWidget);

    await tester.tap(find.text('New holding'));
    await tester.pumpAndSettle();
    expect(find.text('Amount you put in'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Account name'), 'Risevest dollar fund');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount you put in'), '200000');
    await tester.enterText(find.widgetWithText(TextFormField, 'What it’s worth now (optional)'), '230000');
    await tester.ensureVisible(find.text('Add account'));
    await tester.tap(find.text('Add account'));
    await settleWithDb(tester);

    expect(find.text('Risevest dollar fund'), findsOneWidget);
    expect(find.text('+₦30,000.00 (+15.0%)'), findsOneWidget);
  });
}
