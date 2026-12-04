import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/books_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final now = DateTime.now();

/// Access with ₦100,000 from 60 days ago; a closed cycle (40 → 5 days ago)
/// with a ₦5,000 expense; the current cycle since 5 days ago.
Future<void> Function(AppDatabase) seed({bool balanced = false}) => (db) async {
      final a = await AccountRepository(db).create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 10000000,
          openingAt: now.subtract(const Duration(days: 60)), colorValue: 0);
      final cycles = CycleRepository(db);
      await cycles.startNew(now.subtract(const Duration(days: 40)));
      final food = await (db.select(db.categories)..where((c) => c.name.equals('Food & groceries'))).getSingle();
      await EntryRepository(db).save(EntryDraft(
          kind: EntryKind.expense, amount: 500000, accountId: a.id, categoryId: food.id,
          occurredAt: now.subtract(const Duration(days: 20)), note: 'Market'));
      await cycles.startNew(now.subtract(const Duration(days: 5)));
      if (balanced) {
        final closed = (await cycles.watchAll().first).first;
        await BooksRepository(db).balanceBooks(cycle: closed, actual: {});
      }
    };

void main() {
  testWidgets('balance last cycle: enter the real balance, difference recorded, cycle locked', (tester) async {
    await pumpApp(tester, seed: seed());

    // The running cycle's books, collapsed to one line: nothing happened
    // yet, so b/f = c/f = ₦95,000. Expanded, it shows the breakdown.
    expect(find.textContaining('b/f ₦95,000.00  →  c/f ₦95,000.00'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    expect(find.text('Carried forward so far (c/f)'), findsOneWidget);
    expect(find.text('Check balances'), findsOneWidget);

    // A reminder to balance last cycle.
    await tester.tap(find.textContaining('Balance the books for'));
    await settleWithDb(tester);
    expect(find.text('Records: ₦95,000.00'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '90800');
    await tester.pump();
    expect(find.text('₦4,200.00 unrecorded spending'), findsOneWidget);
    expect(find.textContaining('1 difference'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Balance the books'));
    await settleWithDb(tester);
    expect(find.textContaining('Books balanced and locked'), findsOneWidget);
    expect(find.textContaining('Balance the books for'), findsNothing);
    // The difference moved c/f down.
    expect(find.textContaining('c/f ₦90,800.00'), findsOneWidget);

    // Last cycle now shows the check and a Balanced badge.
    await tester.tap(find.byTooltip('Previous cycle'));
    await settleWithDb(tester);
    expect(find.byIcon(Icons.verified_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    expect(find.text('Balance check'), findsOneWidget);
    expect(find.text('± Balance checks'), findsOneWidget);
    expect(find.textContaining('Balanced on '), findsOneWidget);
    expect(find.text('Unlock'), findsOneWidget);
  });

  testWidgets('editing inside a balanced cycle asks to unlock first', (tester) async {
    await pumpApp(tester, seed: seed(balanced: true));
    await tester.tap(find.byTooltip('Previous cycle'));
    await settleWithDb(tester);
    expect(find.byIcon(Icons.verified_outlined), findsOneWidget);

    await tester.tap(find.text('Food & groceries'));
    await settleWithDb(tester);
    await tapKey(tester, '+');
    await tapKey(tester, '1');
    await tester.tap(find.text('SAVE'));
    await settleWithDb(tester);

    expect(find.text('Books are balanced'), findsOneWidget);
    await tester.tap(find.text('Unlock'));
    await settleWithDb(tester);

    // Saved, and the cycle is no longer marked balanced.
    expect(find.text('Edit entry'), findsNothing);
    expect(find.byIcon(Icons.verified_outlined), findsNothing);
    expect(find.text('−₦5,001.00'), findsWidgets);
  });

  testWidgets('By account shows each account\'s b/f and c/f', (tester) async {
    await pumpApp(tester, seed: seed());
    await tester.tap(find.byTooltip('Previous cycle'));
    await settleWithDb(tester);
    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    await tester.tap(find.text('By account'));
    await tester.pumpAndSettle();
    expect(find.textContaining('b/f ₦100,000.00 · in ₦0.00 · out ₦5,000.00'), findsOneWidget);
  });
}
