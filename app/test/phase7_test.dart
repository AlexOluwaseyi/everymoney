import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:everyday_mo/core/money.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/books_repository.dart';
import 'package:everyday_mo/data/repositories/category_repository.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  group('repositories', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('changing a starting balance is refused while any books are balanced', () async {
      final accounts = AccountRepository(db);
      final a = await accounts.create(
          name: 'Access', kind: AccountKind.bank, openingBalance: 100, openingAt: DateTime(2026), colorValue: 0);
      final cycles = CycleRepository(db);
      await cycles.startNew(DateTime(2026, 10, 25));
      await cycles.startNew(DateTime(2026, 11, 25));
      await BooksRepository(db).balanceBooks(cycle: (await cycles.watchAll().first).first, actual: {});

      // Renaming is fine; the balance doesn't move.
      await accounts.update(a.id, const AccountsCompanion(name: Value('Access Salary')));
      // The same starting balance again is fine too.
      await accounts.update(a.id, const AccountsCompanion(openingBalance: Value(100)));

      expect(() => accounts.update(a.id, const AccountsCompanion(openingBalance: Value(999))),
          throwsA(isA<BooksLockedException>().having((e) => e.cycles.length, 'cycles', 1)));
      expect(() => accounts.update(a.id, AccountsCompanion(openingAt: Value(DateTime(2025)))),
          throwsA(isA<BooksLockedException>()));
      expect(() => accounts.delete(a.id), throwsA(isA<BooksLockedException>()));

      final locked = await BooksRepository.lockedCycles(db);
      await BooksRepository(db).unlockAll(locked.map((c) => c.id));
      await accounts.update(a.id, const AccountsCompanion(openingBalance: Value(999)));
      expect((await accounts.getById(a.id))!.openingBalance, 999);
    });

    test('categories: create, no duplicate names, rename, archive', () async {
      final repo = CategoryRepository(db);
      final id = await repo.create(name: 'Pets', kind: CategoryKind.expense, iconKey: 'pets', colorValue: 1);
      expect(() => repo.create(name: ' pets ', kind: CategoryKind.expense, iconKey: 'misc', colorValue: 1),
          throwsA(isA<CategoryException>()));
      // The same name is fine for the other kind.
      await repo.create(name: 'Pets', kind: CategoryKind.income, iconKey: 'pets', colorValue: 1);

      final pets = (await repo.watchAll(kind: CategoryKind.expense).first).firstWhere((c) => c.id == id);
      await repo.update(pets, name: 'Pets & vet', colorValue: 2);
      expect(() => repo.update(pets, name: 'Health'), throwsA(isA<CategoryException>()));

      await repo.setArchived(id, true);
      expect((await repo.watchAll().first).map((c) => c.name), isNot(contains('Pets & vet')));
      final all = await repo.watchAll(includeArchived: true).first;
      expect(all.firstWhere((c) => c.id == id).archived, isTrue);
    });
  });

  group('screens', () {
    tearDown(() => Money.currency = 'NGN');

    Future<void> openMore(WidgetTester tester, String item) async {
      await tester.tap(find.text('More'));
      await settleWithDb(tester);
      await tester.tap(find.text(item));
      await settleWithDb(tester);
    }

    testWidgets('currency and theme apply across the app', (tester) async {
      await pumpApp(tester, seed: (db) async {
        await AccountRepository(db).create(
            name: 'Access', kind: AccountKind.bank, openingBalance: 1310000, openingAt: DateTime(2026), colorValue: 0);
      });
      await openMore(tester, 'Settings');

      await tester.tap(find.byType(DropdownMenu<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('US dollar (USD)').last);
      await settleWithDb(tester);
      await tester.tap(find.text('Dark'));
      await settleWithDb(tester);
      expect(Theme.of(tester.element(find.text('Settings').first)).brightness, Brightness.dark);

      await tester.tap(find.text('Accounts'));
      await settleWithDb(tester);
      expect(find.text(r'$13,100.00'), findsWidgets);
      expect(find.textContaining('₦'), findsNothing);
    });

    testWidgets('add a category, then archive it', (tester) async {
      await pumpApp(tester);
      await openMore(tester, 'Categories');
      await tester.tap(find.text('New category'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Pets');
      await tester.tap(find.bySemanticsLabel('pets'));
      await tester.pump();
      await tester.ensureVisible(find.text('Add category'));
      await tester.tap(find.text('Add category'));
      await settleWithDb(tester);
      // New categories go to the end of their list.
      await tester.scrollUntilVisible(find.text('Pets'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Pets'), findsOneWidget);

      await tester.tap(find.text('Pets'));
      await tester.pumpAndSettle();
      final archive = find.textContaining('Archive (keeps');
      await tester.ensureVisible(archive);
      await tester.tap(archive);
      await settleWithDb(tester);
      await tester.scrollUntilVisible(find.text('Archived'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Archived'), findsOneWidget);
    });
  });
}
