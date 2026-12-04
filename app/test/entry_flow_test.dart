import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> tapKey(WidgetTester tester, String label) => tester.tap(find.byKey(ValueKey('key-$label')));

Future<void> addAccount(WidgetTester tester, String name, String balance) async {
  await tester.tap(find.text('Add new account'));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Account name'), name);
  await tester.enterText(find.widgetWithText(TextFormField, 'Current balance'), balance);
  final save = find.widgetWithText(FilledButton, 'Add account');
  await tester.ensureVisible(save); // the form scrolls on small phones
  await tester.pumpAndSettle();
  await tester.tap(save);
  await settleWithDb(tester);
}

void main() {
  testWidgets('add an account, record an expense with the keypad, see it everywhere', (tester) async {
    await pumpApp(tester);

    // 1. Records is empty and points to accounts first.
    expect(find.textContaining('Start by adding your accounts'), findsOneWidget);

    // 2. Add an account with ₦10,000.
    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);
    await addAccount(tester, 'Access', '10000');
    expect(find.text('Access'), findsOneWidget);
    expect(find.text('₦10,000.00'), findsWidgets);

    // 3. Add a ₦2,500 food expense: 1000 × 2 + 500 on the keypad.
    await tester.tap(find.byTooltip('Add entry'));
    await settleWithDb(tester);
    expect(find.text('New entry'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Access').last);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food & groceries'));
    await tester.pumpAndSettle();

    for (final k in ['1', '0', '0', '0', '×', '2', '+', '5', '0', '0']) {
      await tapKey(tester, k);
    }
    await tester.pump();
    expect(find.text('1,000×2+500'), findsOneWidget);
    expect(find.text('= ₦2,500.00'), findsOneWidget);

    await tester.tap(find.text('SAVE'));
    await settleWithDb(tester);

    // 4. Back on Accounts: the balance went down.
    expect(find.text('New entry'), findsNothing);
    expect(find.text('₦7,500.00'), findsWidgets);

    // 5. Records shows the entry and this month's totals.
    await tester.tap(find.text('Records'));
    await settleWithDb(tester);
    expect(find.text('Food & groceries'), findsOneWidget);
    expect(find.text('−₦2,500.00'), findsWidgets); // the row and the TOTAL

    // 6. Tap it to edit, then delete it, then undo.
    await tester.tap(find.text('Food & groceries'));
    await settleWithDb(tester);
    expect(find.text('Edit entry'), findsOneWidget);
    expect(find.text('2,500'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete'));
    await settleWithDb(tester);
    expect(find.text('Food & groceries'), findsNothing);
    await tester.tap(find.text('Undo'));
    await settleWithDb(tester);
    expect(find.text('Food & groceries'), findsOneWidget);
  });

  testWidgets('a transfer moves money and is not counted as spending', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);
    await addAccount(tester, 'Access', '200000');
    await addAccount(tester, 'PiggyVest', '0');

    await tester.tap(find.byTooltip('Add entry'));
    await settleWithDb(tester);
    await tester.tap(find.text('Transfer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Account').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Access').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Account').last);
    await tester.pumpAndSettle();
    // "From" is hidden from the "To" list, so only PiggyVest is offered.
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Access')), findsNothing);
    await tester.tap(find.text('PiggyVest').last);
    await tester.pumpAndSettle();
    for (final k in ['1', '5', '0', '0', '0', '0']) {
      await tapKey(tester, k);
    }
    await tester.tap(find.text('SAVE'));
    await settleWithDb(tester);

    expect(find.text('₦50,000.00'), findsOneWidget); // Access
    expect(find.text('₦150,000.00'), findsOneWidget); // PiggyVest
    expect(find.text('₦200,000.00'), findsWidgets); // total unchanged

    await tester.tap(find.text('Records'));
    await settleWithDb(tester);
    expect(find.text('Access → PiggyVest'), findsOneWidget);
    // A transfer is neither income nor spending: EXPENSE, INCOME, TOTAL all 0.
    expect(find.text('₦0.00'), findsNWidgets(3));
  });

  testWidgets('a hardware keyboard types into the keypad and Enter saves', (tester) async {
    await pumpApp(tester, size: const Size(1200, 900));
    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);
    await addAccount(tester, 'Cash', '0');
    await tester.tap(find.byTooltip('Add entry'));
    await settleWithDb(tester);

    for (final k in [LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit2, LogicalKeyboardKey.period, LogicalKeyboardKey.digit5]) {
      await tester.sendKeyEvent(k);
    }
    await tester.pump();
    expect(find.text('42.5'), findsOneWidget);

    // Enter tries to save; with no category yet it explains what's missing.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settleWithDb(tester);
    expect(find.text('Choose an account.'), findsOneWidget);
  });
}
