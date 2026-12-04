import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/providers.dart';
import 'package:everyday_mo/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Widget tests run on a fake clock, but SQLite answers in real time. Any step
/// that waits for the database goes through `tester.runAsync`, which lets
/// real time pass.
Future<void> settleWithDb(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

/// Runs the whole app with an in-memory database at a given screen size.
Future<void> pumpApp(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  // closeStreamsSynchronously: drift otherwise keeps live queries open on a
  // timer for a moment after the last listener leaves, which a test flags as
  // a leaked timer.
  final db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
  await tester.pumpWidget(ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: const EverydayMoApp(),
  ));
  await settleWithDb(tester);
  addTearDown(() async {
    // Unmount first so streams are cancelled before the database closes.
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
}

void main() {
  testWidgets('phone width uses a bottom navigation bar', (tester) async {
    await pumpApp(tester, const Size(400, 800));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('wide screens use a side rail', (tester) async {
    await pumpApp(tester, const Size(1200, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('EveryDay Mo'), findsOneWidget);
  });

  testWidgets('More tab reads categories from the database', (tester) async {
    await pumpApp(tester, const Size(400, 800));
    await tester.tap(find.text('More'));
    await settleWithDb(tester);
    expect(find.text('Income categories'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);
  });
}
