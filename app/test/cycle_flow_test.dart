import 'package:everyday_mo/core/cycles.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final now = DateTime.now();

/// One account; optionally cycles starting [cycleAgo] before now, and
/// expenses ([category], [ago]).
Future<void> Function(AppDatabase) seedWith({
  List<Duration> cycleAgo = const [],
  List<(String, Duration)> expenses = const [],
}) =>
    (db) async {
      final acc = await AccountRepository(db).create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 10000000, openingAt: now.subtract(const Duration(days: 90)), colorValue: 0);
      for (final d in cycleAgo) {
        await CycleRepository(db).startNew(now.subtract(d));
      }
      for (final (name, ago) in expenses) {
        final cat = await (db.select(db.categories)..where((c) => c.name.equals(name))).getSingle();
        await EntryRepository(db).save(EntryDraft(
            kind: EntryKind.expense, amount: 50000, accountId: acc.id, categoryId: cat.id, occurredAt: now.subtract(ago)));
      }
    };

void main() {
  testWidgets('start the first cycle from Records, undo it, start it again', (tester) async {
    await pumpApp(tester, seed: seedWith());

    // No cycles: Records shows the month and an invitation.
    expect(find.text('Track by pay cycle'), findsOneWidget);
    await tester.tap(find.text('Start a cycle'));
    await tester.pumpAndSettle();
    expect(find.text('Start your first cycle'), findsOneWidget);
    expect(find.text('Right now'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Start cycle'));
    await settleWithDb(tester);

    expect(find.textContaining('New cycle started'), findsOneWidget);
    expect(find.text('Track by pay cycle'), findsNothing);
    expect(find.textContaining('Since '), findsOneWidget);
    expect(find.textContaining('Day 1 ·'), findsOneWidget);
    expect(find.text('Start new cycle'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await settleWithDb(tester);
    expect(find.text('Track by pay cycle'), findsOneWidget);
  });

  testWidgets('saving salary offers a new cycle; older entries stay in the old one', (tester) async {
    final db = await pumpApp(tester,
        seed: seedWith(cycleAgo: [const Duration(days: 30)], expenses: [('Food & groceries', const Duration(hours: 2))]));
    expect(find.text('Food & groceries'), findsOneWidget);

    // Record salary through the editor. The only account is picked for you.
    await tester.tap(find.byTooltip('Add entry'));
    await settleWithDb(tester);
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salary'));
    await tester.pumpAndSettle();
    for (final k in ['6', '5', '0', '0', '0', '0']) {
      await tapKey(tester, k);
    }
    await tester.tap(find.text('SAVE'));
    await settleWithDb(tester);

    expect(find.textContaining('Salary’s in'), findsOneWidget);
    await tester.tap(find.text('Start cycle'));
    await settleWithDb(tester);

    // Now on the new cycle: the salary is in it, the earlier meal is not.
    expect(find.textContaining('Day 1 ·'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);
    expect(find.text('Food & groceries'), findsNothing);

    // Step back: the previous cycle has the meal, not the salary.
    await tester.tap(find.byTooltip('Previous cycle'));
    await settleWithDb(tester);
    expect(find.text('Food & groceries'), findsOneWidget);
    expect(find.text('Salary'), findsNothing);
    final cycles = (await tester.runAsync(() => CycleRepository(db).watchAll().first))!;
    expect(cycles, hasLength(2));
    expect(find.text(cycleLabel(cycles.first)), findsOneWidget);
  });

  testWidgets('an entry can be moved to the previous cycle', (tester) async {
    await pumpApp(tester,
        seed: seedWith(
          cycleAgo: [const Duration(days: 40), const Duration(days: 5)],
          expenses: [('Rent & housing', Duration.zero)],
        ));

    await tester.tap(find.text('Rent & housing'));
    await settleWithDb(tester);
    await tester.tap(find.textContaining('Counts in:'));
    await tester.pumpAndSettle();
    expect(find.text('By its date'), findsOneWidget);
    // Options: [heading, previous cycle, this cycle].
    await tester.tap(find.byType(ListTile).at(1));
    await tester.pumpAndSettle();
    expect(find.textContaining('(moved)'), findsOneWidget);
    await tester.tap(find.text('SAVE'));
    await settleWithDb(tester);

    expect(find.text('Rent & housing'), findsNothing);
    await tester.tap(find.byTooltip('Previous cycle'));
    await settleWithDb(tester);
    expect(find.text('Rent & housing'), findsOneWidget);
  });

  testWidgets('Cycles page lists cycles newest first and removes one', (tester) async {
    await pumpApp(tester, seed: seedWith(cycleAgo: [const Duration(days: 40), const Duration(days: 5)]));
    await tester.tap(find.text('More'));
    await settleWithDb(tester);
    expect(find.textContaining('Current: Since'), findsOneWidget);
    await tester.tap(find.text('Cycles'));
    await settleWithDb(tester);

    // Numbered oldest = 1; the newest (2) is listed first.
    final avatars = find.descendant(of: find.byType(CircleAvatar), matching: find.byType(Text));
    expect(tester.widget<Text>(avatars.first).data, '2');

    await tester.tap(find.byTooltip('Cycle options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Remove cycle 2?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await settleWithDb(tester);
    expect(find.byTooltip('Cycle options'), findsOneWidget);
  });
}
