import 'package:everyday_mo/core/app_links.dart';
import 'package:everyday_mo/core/router.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/features/accounts/account_form.dart';
import 'package:everyday_mo/features/entries/entry_editor_screen.dart';
import 'package:everyday_mo/features/links/app_links.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

const income = 'everydaymo://app/entry/new?kind=income';
const expense = 'everydaymo://app/entry/new?kind=expense';
const investment = 'everydaymo://app/more/investments?add=1';
const records = 'everydaymo://app/records';

Future<void> oneAccount(AppDatabase db) => AccountRepository(db)
    .create(name: 'Access', kind: AccountKind.bank, openingBalance: 1000000, openingAt: DateTime(2026), colorValue: 0);

/// Delivers [link] the way the phone does while the app is running.
Future<void> send(WidgetTester tester, String link) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': link, 'state': null}),
    ),
    (_) {},
  );
}

Future<void> open(WidgetTester tester, String link) async {
  await send(tester, link);
  await settleWithDb(tester);
}

/// Starts the app from [link], as when it wasn't running.
Future<void> coldStart(WidgetTester tester, String link, {Future<void> Function(AppDatabase)? seed}) async {
  tester.platformDispatcher.defaultRouteNameTestValue = link;
  addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
  await pumpApp(tester, seed: seed);
}

EntryKind shownKind(WidgetTester tester) =>
    tester.widget<SegmentedButton<EntryKind>>(find.byType(SegmentedButton<EntryKind>)).selected.single;

String get path => appRouter.state.uri.toString();

void main() {
  test('only the exact links do anything; other ones just open the app', () {
    AppLink? parse(String s) => AppLink.parse(Uri.parse(s));
    expect(parse(records), AppLink.records);
    expect(parse(income), AppLink.addIncome);
    expect(parse(expense), AppLink.addExpense);
    expect(parse(investment), AppLink.addInvestment);
    for (final odd in [
      'everydaymo://app',
      'everydaymo://other/entry/new?kind=income',
      'everydaymo://app/entry/new?kind=transfer',
      'everydaymo://app/entry/new?kind=%zz',
      'everydaymo://app/entry/some-id',
      'everydaymo://app/more/data/import',
    ]) {
      expect(parse(odd), AppLink.records, reason: odd);
    }
    // Ordinary addresses, in the app and on the web, are left alone.
    for (final own in ['/', '/entry/new?kind=income', 'https://example.com/records']) {
      expect(parse(own), isNull, reason: own);
    }
  });

  testWidgets('starting the app: New entry opens over Records, and Close goes back there', (tester) async {
    await coldStart(tester, income, seed: oneAccount);
    expect(find.text('New entry'), findsOneWidget);
    expect(shownKind(tester), EntryKind.income);

    await tester.tap(find.byType(CloseButton));
    await settleWithDb(tester);
    expect(find.byType(EntryEditorScreen), findsNothing);
    expect(path, '/records');
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('starting the app: the phone’s Back button and Save both land on Records', (tester) async {
    await coldStart(tester, expense, seed: oneAccount);
    expect(shownKind(tester), EntryKind.expense);
    await tester.binding.handlePopRoute();
    await settleWithDb(tester);
    expect(path, '/records');

    await open(tester, expense);
    await tapKey(tester, '5');
    await tester.tap(find.text('Category').last);
    await settleWithDb(tester);
    await tester.tap(find.text('Food & groceries'));
    await settleWithDb(tester);
    await tester.tap(find.text('SAVE'));
    await settleWithDb(tester);
    expect(find.textContaining('Saved'), findsOneWidget);
    expect(path, '/records');
  });

  testWidgets('starting the app: Add investment opens the form on Investments', (tester) async {
    await coldStart(tester, investment);
    expect(path, '/more/investments');
    expect(find.byType(AccountForm), findsOneWidget);
    expect(tester.widget<AccountForm>(find.byType(AccountForm)).initialKind, AccountKind.investment);
  });

  testWidgets('a link that arrives before anything is drawn is kept until it can open', (tester) async {
    appLinkInbox.listen(); // as main() does
    await send(tester, income);
    await pumpApp(tester, seed: oneAccount);
    expect(shownKind(tester), EntryKind.income);
    await tester.tap(find.byType(CloseButton));
    await settleWithDb(tester);
    expect(path, '/records');
  });

  testWidgets('the router alone sends any link to Records', (tester) async {
    await pumpApp(tester);
    for (final link in [income, investment, 'everydaymo://app/nowhere', 'everydaymo://app']) {
      appRouter.go('/accounts');
      await settleWithDb(tester);
      appRouter.go(link);
      await settleWithDb(tester);
      expect(path, '/records', reason: link);
    }
  });

  testWidgets('already open: a new entry opens over the current screen, and closes back to it', (tester) async {
    await pumpApp(tester, seed: oneAccount);
    await tester.tap(find.text('Budgets'));
    await settleWithDb(tester);
    await open(tester, expense);
    expect(find.text('New entry'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await settleWithDb(tester);
    expect(path, '/budgets');
  });

  testWidgets('tapping again never stacks editors, and keeps the amount typed', (tester) async {
    await pumpApp(tester, seed: oneAccount);
    // Twice before anything has had time to load.
    await send(tester, income);
    await send(tester, expense);
    await settleWithDb(tester);
    expect(find.byType(EntryEditorScreen, skipOffstage: false), findsOneWidget);
    expect(shownKind(tester), EntryKind.expense);

    await tapKey(tester, '7');
    await tester.pump();
    await open(tester, income);
    expect(shownKind(tester), EntryKind.income);
    expect(tester.widget<Text>(find.byKey(const Key('amount'))).data, '7');

    // Switched by hand, then the same button again: it means income.
    await tester.tap(find.text('Transfer'));
    await tester.pump();
    await open(tester, income);
    expect(shownKind(tester), EntryKind.income);

    // The logo brings the app back without losing the entry.
    await open(tester, records);
    expect(tester.widget<Text>(find.byKey(const Key('amount'))).data, '7');

    await tester.tap(find.byType(CloseButton));
    await settleWithDb(tester);
    expect(find.byType(EntryEditorScreen, skipOffstage: false), findsNothing);
    expect(path, '/records');
  });

  testWidgets('a category picker left open closes, so it can’t offer the wrong kind', (tester) async {
    await pumpApp(tester, seed: oneAccount);
    await open(tester, expense);
    await tester.tap(find.text('Category').last);
    await settleWithDb(tester);
    expect(find.text('Food & groceries'), findsOneWidget);
    await open(tester, income);
    expect(find.text('Food & groceries'), findsNothing);
    expect(shownKind(tester), EntryKind.income);
  });

  testWidgets('Add investment: one form however often it’s tapped, and it stays closed', (tester) async {
    await pumpApp(tester);
    await open(tester, investment);
    await open(tester, investment);
    expect(find.byType(AccountForm, skipOffstage: false), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settleWithDb(tester);
    expect(find.byType(AccountForm), findsNothing);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark; // redraws everything
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await settleWithDb(tester);
    expect(find.byType(AccountForm), findsNothing);

    await open(tester, investment); // already on Investments
    expect(find.byType(AccountForm), findsOneWidget);
  });

  testWidgets('with no account yet, Add expense explains and opens the account form, once', (tester) async {
    await coldStart(tester, expense);
    expect(find.byType(EntryEditorScreen), findsNothing);
    expect(find.text('Add an account'), findsOneWidget);
    expect(find.textContaining('Add an account first'), findsOneWidget);
    await open(tester, income);
    expect(find.byType(AccountForm, skipOffstage: false), findsOneWidget);
    expect(find.textContaining('Add an account first'), findsOneWidget);
  });

  testWidgets('the logo opens Records, and an unknown link does too', (tester) async {
    await pumpApp(tester, seed: oneAccount);
    for (final link in [records, 'everydaymo://app/more/data/import']) {
      appRouter.go('/accounts');
      await settleWithDb(tester);
      await open(tester, link);
      expect(path, '/records', reason: link);
    }
  });

  testWidgets('ordinary web addresses still go straight to their page', (tester) async {
    await pumpApp(tester, seed: oneAccount);
    await open(tester, '/more/investments');
    expect(path, '/more/investments');
    expect(find.byType(AccountForm), findsNothing);
    await open(tester, '/entry/new?kind=income');
    expect(shownKind(tester), EntryKind.income);
  });
}
