import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets('phone width uses a bottom navigation bar', (tester) async {
    await pumpApp(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('wide screens use a side rail', (tester) async {
    await pumpApp(tester, size: const Size(1200, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('EveryDay Mo'), findsOneWidget);
  });

  testWidgets('More tab reads categories from the database', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('More'));
    await settleWithDb(tester);
    await tester.tap(find.text('Categories'));
    await settleWithDb(tester);
    expect(find.text('Income categories'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);
  });
}
