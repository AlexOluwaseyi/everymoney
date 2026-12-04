import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/budget_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final now = DateTime.now();

/// Two cycles. Last cycle: salary 650k, rent 150k. This cycle (since 5 days
/// ago): salary 650k, rent 150k, food 30k, ₦100k to PiggyVest.
/// Last cycle had budgets for Food (₦20,000) and Rent (₦150,000).
Future<void> seed(AppDatabase db) async {
  final accounts = AccountRepository(db);
  final access = await accounts.create(
      name: 'Access', kind: AccountKind.bank, openingBalance: 0, openingAt: now.subtract(const Duration(days: 90)), colorValue: 0);
  final piggy = await accounts.create(
      name: 'PiggyVest', kind: AccountKind.savings, openingBalance: 0, openingAt: now.subtract(const Duration(days: 90)), colorValue: 0);
  final cycles = CycleRepository(db), entries = EntryRepository(db);
  Future<String> cat(String n) async => (await (db.select(db.categories)..where((c) => c.name.equals(n))).getSingle()).id;
  final salary = await cat('Salary'), rent = await cat('Rent & housing'), food = await cat('Food & groceries');
  Future<void> add(EntryKind k, int a, Duration ago, {String? c, String? to}) => entries.save(EntryDraft(
      kind: k, amount: a, accountId: access.id, toAccountId: to, categoryId: c, occurredAt: now.subtract(ago)));

  final last = await cycles.startNew(now.subtract(const Duration(days: 35)));
  await add(EntryKind.income, 65000000, const Duration(days: 35), c: salary);
  await add(EntryKind.expense, 15000000, const Duration(days: 34), c: rent);
  await cycles.startNew(now.subtract(const Duration(days: 5)));
  await add(EntryKind.income, 65000000, const Duration(days: 5), c: salary);
  await add(EntryKind.expense, 15000000, const Duration(days: 4), c: rent);
  await add(EntryKind.expense, 3000000, const Duration(days: 1), c: food);
  await add(EntryKind.transfer, 10000000, const Duration(days: 3), to: piggy.id);

  final budgets = BudgetRepository(db);
  await budgets.setLimit(categoryId: food, periodKey: 'cycle:$last', limit: 2000000);
  await budgets.setLimit(categoryId: rent, periodKey: 'cycle:$last', limit: 15000000);
}

void main() {
  testWidgets('Analysis: verdict, trend and ranked categories', (tester) async {
    await pumpApp(tester, seed: seed);
    await tester.tap(find.text('Analysis'));
    await settleWithDb(tester);

    expect(find.text('You are gaining'), findsOneWidget);
    expect(find.text('+₦470,000.00'), findsOneWidget); // 650k − 150k − 30k
    expect(find.textContaining('₦100,000.00 went into savings'), findsOneWidget);
    expect(find.text('You kept 72% of your income.'), findsOneWidget);
    expect(find.text('Income vs spending, last 2 cycles'), findsOneWidget);

    // Ranked largest first (scroll down to the breakdown first).
    await tester.scrollUntilVisible(find.text('Food & groceries'), 300, scrollable: find.byType(Scrollable).first);
    final rent = tester.getTopLeft(find.text('Rent & housing')).dy;
    final food = tester.getTopLeft(find.text('Food & groceries')).dy;
    expect(rent, lessThan(food));
    expect(find.text('Spent ₦180,000.00 in 2 categories'), findsOneWidget);

    await tester.ensureVisible(find.text('Income').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income').last);
    await tester.pumpAndSettle();
    expect(find.text('Received ₦650,000.00 in 1 category'), findsOneWidget);
  });

  testWidgets('the period chosen on one tab is the period on the others', (tester) async {
    await pumpApp(tester, seed: seed);
    await tester.tap(find.text('Analysis'));
    await settleWithDb(tester);
    await tester.tap(find.byTooltip('Previous cycle'));
    await settleWithDb(tester);
    expect(find.text('+₦500,000.00'), findsOneWidget);

    await tester.tap(find.text('Records'));
    await settleWithDb(tester);
    expect(find.text('Start new cycle'), findsNothing); // not on the running cycle
    expect(find.text('+₦500,000.00'), findsOneWidget); // Records' TOTAL for last cycle
  });

  testWidgets('Budgets: copy last cycle, see over-budget, set a new limit', (tester) async {
    await pumpApp(tester, seed: seed);
    await tester.tap(find.text('Budgets'));
    await settleWithDb(tester);

    expect(find.textContaining('No limits for'), findsOneWidget);
    await tester.tap(find.textContaining('Copy 2 limits from'));
    await settleWithDb(tester);

    // Food: ₦30,000 spent of ₦20,000.
    expect(find.text('₦30,000.00 of ₦20,000.00'), findsOneWidget);
    expect(find.text('₦10,000.00 over'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(find.text('₦0.00 left'), findsOneWidget); // Rent exactly on budget

    // Set a limit for Transport from "Not budgeted".
    final transport = find.ancestor(of: find.text('Transport & fuel'), matching: find.byType(ListTile));
    await tester.ensureVisible(transport);
    await tester.tap(find.descendant(of: transport, matching: find.text('Set budget')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '45000');
    await tester.tap(find.text('Save'));
    await settleWithDb(tester);
    await tester.scrollUntilVisible(find.text('₦0.00 of ₦45,000.00'), -200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('₦45,000.00 left'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('TOTAL BUDGET'), -300, scrollable: find.byType(Scrollable).first);
    expect(find.text('₦215,000.00'), findsOneWidget); // total budget 20k + 150k + 45k
  });

  testWidgets('after a gap, Copy limits offers the last cycle, not the gap', (tester) async {
    late String lastLabelStart;
    await pumpApp(tester, seed: (db) async {
      final cycles = CycleRepository(db);
      final food = (await (db.select(db.categories)..where((c) => c.name.equals('Food & groceries'))).getSingle()).id;
      final last = await cycles.startNew(now.subtract(const Duration(days: 35)));
      await cycles.endCurrent(now.subtract(const Duration(days: 10))); // a gap follows
      await cycles.startNew(now.subtract(const Duration(days: 5)));
      await BudgetRepository(db).setLimit(categoryId: food, periodKey: 'cycle:$last', limit: 2000000);
      lastLabelStart = (await cycles.watchAll().first).first.startAt.day.toString();
    });
    await tester.tap(find.text('Budgets'));
    await settleWithDb(tester);
    expect(find.textContaining('Copy 1 limit from'), findsOneWidget);
    expect(find.textContaining('Between cycles'), findsNothing);
    expect(find.textContaining(lastLabelStart), findsWidgets);
    await tester.tap(find.textContaining('Copy 1 limit from'));
    await settleWithDb(tester);
    expect(find.text('₦0.00 of ₦20,000.00'), findsOneWidget);
  });
}
