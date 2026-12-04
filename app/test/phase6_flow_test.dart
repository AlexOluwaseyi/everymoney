import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final now = DateTime.now();
final longAgo = now.subtract(const Duration(days: 400));

Future<String> cat(AppDatabase db, String name) async =>
    (await (db.select(db.categories)..where((c) => c.name.equals(name))).getSingle()).id;

void main() {
  testWidgets('investments: update the value, see the gain', (tester) async {
    await pumpApp(tester, seed: (db) async {
      final accounts = AccountRepository(db);
      final access = await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: longAgo, colorValue: 0);
      final bamboo = await accounts.create(
          name: 'Bamboo', kind: AccountKind.investment, openingBalance: 20000000, openingAt: longAgo, colorValue: 0);
      await EntryRepository(db).save(EntryDraft(kind: EntryKind.transfer, amount: 30000000, accountId: access.id,
          toAccountId: bamboo.id, occurredAt: now.subtract(const Duration(days: 3))));
    });
    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);
    await tester.tap(find.text('Bamboo'));
    await settleWithDb(tester);
    expect(find.text('Put in'), findsOneWidget);

    await tester.tap(find.text('Update value'));
    await tester.pumpAndSettle();
    expect(find.text('Records say ₦500,000.00'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '565000');
    await tester.tap(find.text('Save'));
    await settleWithDb(tester);

    expect(find.text('Gain of ₦65,000.00 recorded on Bamboo'), findsOneWidget);
    expect(find.text('+₦65,000.00 (+13.0%)'), findsOneWidget);
    expect(find.text('₦500,000.00'), findsOneWidget); // put in is unchanged
    // The record is below the growth chart.
    await tester.scrollUntilVisible(find.text('Value change'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Value change'), findsOneWidget);
  });

  testWidgets('goals: progress, what to save each month, Add money starts a transfer', (tester) async {
    await pumpApp(tester, seed: (db) async {
      final accounts = AccountRepository(db);
      await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 100000000, openingAt: longAgo, colorValue: 0);
      await accounts.create(
          name: 'Rent 2027', kind: AccountKind.savings, openingBalance: 30000000, openingAt: longAgo, colorValue: 0,
          goalTarget: 180000000, goalDueAt: now.add(const Duration(days: 182)));
      await accounts.create(
          name: 'PiggyVest', kind: AccountKind.savings, openingBalance: 0, openingAt: longAgo, colorValue: 0);
    });
    await tester.tap(find.text('More'));
    await settleWithDb(tester);
    await tester.tap(find.text('Goals'));
    await settleWithDb(tester);

    expect(find.text('₦300,000.00 of ₦1,800,000.00'), findsOneWidget);
    expect(find.text('17%'), findsOneWidget);
    // 182 days ≈ 5.98 months → 5 whole months, ₦1.5M left.
    expect(find.textContaining('Put away about ₦300,000.00 a month'), findsOneWidget);
    // PiggyVest is a savings account without a goal yet.
    expect(find.widgetWithText(OutlinedButton, 'Set a goal'), findsOneWidget);

    await tester.tap(find.text('Add money'));
    await settleWithDb(tester);
    expect(find.text('New entry'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Rent 2027'), findsOneWidget); // To
    expect(find.widgetWithText(OutlinedButton, 'Access'), findsOneWidget); // From (first account)
  });

  testWidgets('plan: projects the next cycle from your habits; assumptions can be changed', (tester) async {
    await pumpApp(tester, seed: (db) async {
      final accounts = AccountRepository(db);
      final access = await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 0, openingAt: longAgo, colorValue: 0);
      final piggy = await accounts.create(
          name: 'PiggyVest', kind: AccountKind.savings, openingBalance: 0, openingAt: longAgo, colorValue: 0);
      final cycles = CycleRepository(db), entries = EntryRepository(db);
      final salary = await cat(db, 'Salary'), food = await cat(db, 'Food & groceries');
      Future<void> add(EntryKind k, int naira, int daysAgo, {String? c, String? to}) => entries.save(EntryDraft(
          kind: k, amount: naira * 100, accountId: access.id, categoryId: c, toAccountId: to,
          occurredAt: now.subtract(Duration(days: daysAgo))));
      // Two finished cycles: ₦650k in, ₦400k / ₦500k spent, ₦50k saved each.
      await cycles.startNew(now.subtract(const Duration(days: 70)));
      await add(EntryKind.income, 650000, 69, c: salary);
      await add(EntryKind.expense, 400000, 60, c: food);
      await add(EntryKind.transfer, 50000, 59, to: piggy.id);
      await cycles.startNew(now.subtract(const Duration(days: 40)));
      await add(EntryKind.income, 650000, 39, c: salary);
      await add(EntryKind.expense, 500000, 30, c: food);
      await add(EntryKind.transfer, 50000, 29, to: piggy.id);
      // This cycle so far: salary in, ₦100k spent.
      await cycles.startNew(now.subtract(const Duration(days: 10)));
      await add(EntryKind.income, 650000, 9, c: salary);
      await add(EntryKind.expense, 100000, 5, c: food);
    });
    await tester.tap(find.text('Analysis'));
    await settleWithDb(tester);
    // Bring the card well above the bottom navigation bar before tapping.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan the next cycle'));
    await settleWithDb(tester);

    // Cash ₦850k − still to spend ₦350k (₦450k usual − ₦100k so far)
    // + ₦650k income − ₦450k spending − ₦50k saving = ₦650k.
    expect(find.text('Covered'), findsOneWidget);
    expect(find.text('+₦850,000.00'), findsOneWidget);
    expect(find.text('−₦350,000.00'), findsOneWidget);
    expect(find.text('+₦650,000.00'), findsNWidgets(3)); // hero, income line, total
    expect(find.text('−₦450,000.00'), findsOneWidget);
    expect(find.text('−₦50,000.00'), findsOneWidget);

    // Planning to spend ₦1.5M instead makes it short by ₦400k.
    await tester.scrollUntilVisible(find.text('Spending next cycle'), 300, scrollable: find.byType(Scrollable).first);
    await tester.enterText(find.widgetWithText(TextField, 'Spending next cycle'), '1500000');
    await settleWithDb(tester);
    await tester.scrollUntilVisible(find.text('Short'), -300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Short'), findsOneWidget);
    expect(find.textContaining('To close the ₦400,000.00 gap'), findsOneWidget);
  });
}
