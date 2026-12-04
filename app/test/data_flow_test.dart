import 'dart:io';

import 'package:drift/native.dart';
import 'package:everyday_mo/data/backup/backup.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final legacy = File('test/fixtures/legacy_sample_backup.json').readAsStringSync();

Future<void> openData(WidgetTester tester) async {
  await tester.tap(find.text('More'));
  await settleWithDb(tester);
  await tester.tap(find.text('Data & backup'));
  await settleWithDb(tester);
}

Future<void> pasteBackup(WidgetTester tester, String text) async {
  await tester.tap(find.text('Paste a backup'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pasting an old EveryDay Mo backup imports it', (tester) async {
    await pumpApp(tester);
    await openData(tester);
    await pasteBackup(tester, legacy);
    expect(find.text('Import from the old EveryDay Mo?'), findsOneWidget);
    await tester.tap(find.text('Import'));
    await settleWithDb(tester);

    expect(find.text('Imported'), findsOneWidget);
    expect(find.textContaining('5 pairs of “Transfer in/out” joined'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);
    expect(find.text('GTBank Salary'), findsOneWidget);
    expect(find.text('₦1,125,000.00'), findsOneWidget); // what the old app showed
  });

  testWidgets('pasted alerts are read, a likely duplicate is left unticked, the rest added', (tester) async {
    await pumpApp(tester, seed: (db) async {
      final a = await AccountRepository(db).create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 0, openingAt: DateTime(2026), colorValue: 0);
      final food = (await (db.select(db.categories)..where((c) => c.name.equals('Food & groceries'))).getSingle()).id;
      // Already recorded by hand: same day, same amount.
      await EntryRepository(db).save(EntryDraft(
          kind: EntryKind.expense, amount: 500000, accountId: a.id, categoryId: food, occurredAt: DateTime(2026, 12, 1, 9)));
    });
    await openData(tester);
    await tester.tap(find.text('Import bank alerts or a statement'));
    await settleWithDb(tester);

    await tester.tap(find.byType(DropdownMenu<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Access').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '''
Acct:**1234
Amt:NGN5,000.00 DR
Desc:POS/SHOPRITE LEKKI
Date:01-12-2026

Acct:**1234
Amt:NGN2,500.00 DR
Desc:NETFLIX.COM
Date:02-12-2026''');
    await tester.tap(find.text('Read alerts'));
    await settleWithDb(tester);

    expect(find.textContaining('Found 2'), findsOneWidget);
    expect(find.text('Possibly already recorded'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Add 1 entry'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Add 1 entry'));
    await settleWithDb(tester);
    expect(find.text('Added 1 entry.'), findsOneWidget);
  });

  testWidgets('restoring a backup replaces what is there', (tester) async {
    // Make a backup elsewhere with one account in it.
    final other = AppDatabase(NativeDatabase.memory());
    final text = (await tester.runAsync(() async {
      await AccountRepository(other).create(
          name: 'From backup', kind: AccountKind.cash, openingBalance: 4200, openingAt: DateTime(2026), colorValue: 0);
      final t = await Backup.export(other);
      await other.close();
      return t;
    }))!;

    await pumpApp(tester, seed: (db) async {
      await AccountRepository(db).create(
          name: 'Here now', kind: AccountKind.cash, openingBalance: 1, openingAt: DateTime(2026), colorValue: 0);
    });
    await openData(tester);
    await pasteBackup(tester, text);
    expect(find.text('Restore this backup?'), findsOneWidget);
    expect(find.textContaining('It has 1 accounts'), findsOneWidget);
    await tester.tap(find.text('Replace everything'));
    await settleWithDb(tester);
    expect(find.text('Backup restored'), findsOneWidget);

    await tester.tap(find.text('Accounts'));
    await settleWithDb(tester);
    expect(find.text('From backup'), findsOneWidget);
    expect(find.text('Here now'), findsNothing);
  });

  testWidgets('pasting something that is not a backup explains, changes nothing', (tester) async {
    await pumpApp(tester);
    await openData(tester);
    await pasteBackup(tester, 'hello');
    await settleWithDb(tester);
    expect(find.textContaining('isn’t a backup'), findsOneWidget);
  });
}
