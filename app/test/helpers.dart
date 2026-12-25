import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:everyday_mo/core/router.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/core/reminders.dart';
import 'package:everyday_mo/data/providers.dart';
import 'package:everyday_mo/features/reminders/reminders.dart';
import 'package:everyday_mo/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Widget tests run on a fake clock, but SQLite answers in real time. Any step
/// that waits for the database goes through `tester.runAsync`, which lets
/// real time pass.
Future<void> settleWithDb(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
  }
}

/// Runs the whole app with an in-memory database at a given screen size.
///
/// Put test data in with [seed], which runs *before* the app is on screen.
/// Writing afterwards can deadlock: each write makes drift re-run the
/// screen's live queries, and those only finish when the fake clock is
/// pumped, which can't happen while the next write is waiting for them.
Future<AppDatabase> pumpApp(
  WidgetTester tester, {
  Size size = const Size(400, 860),
  Future<void> Function(AppDatabase db)? seed,
  FakeReminders? reminders,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  // The router is a global, so reset it to the start for every test.
  appRouter.go('/records');

  // closeStreamsSynchronously: drift otherwise keeps live queries open on a
  // timer for a moment after the last listener leaves, which a test flags as
  // a leaked timer.
  final db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
  if (seed != null) await tester.runAsync(() => seed(db));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      reminderServiceProvider.overrideWithValue(reminders ?? FakeReminders()),
    ],
    child: const EverydayMoApp(),
  ));
  await settleWithDb(tester);
  addTearDown(() async {
    // Unmount first so streams are cancelled before the database closes.
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
  return db;
}

Future<void> tapKey(WidgetTester tester, String label) => tester.tap(find.byKey(ValueKey('key-$label')));

/// Adds an account through the Accounts tab's form (must be on that tab).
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

/// Stands in for the phone's notification scheduler. Unsupported (like the
/// web) unless asked, so other tests don't see the reminder card.
class FakeReminders implements ReminderService {
  FakeReminders({this.supported = false, this.allow = true, this.exact = true});

  /// Whether exact timing is allowed.
  bool exact;
  int exactAsks = 0;

  @override
  Future<bool> canBeExact() async => exact;

  @override
  Future<void> requestExact() async => exactAsks++;

  @override
  final bool supported;

  /// What the permission prompt answers, and whether notifications are allowed.
  bool allow;
  int settingsOpens = 0;

  @override
  Future<bool> notificationsAllowed() async => allow;

  @override
  Future<void> openNotificationSettings() async => settingsOpens++;

  /// Set to make [schedule] wait, like a slow phone.
  Completer<void>? hold;

  /// Every call that reached the phone, in order.
  final calls = <String>[];

  /// What is scheduled now (null: nothing).
  List<ReminderTime>? scheduled;
  int permissionAsks = 0;
  VoidCallback? tap;

  @override
  Future<bool> requestPermission() async {
    permissionAsks++;
    return allow;
  }

  @override
  Future<void> schedule(List<ReminderTime> times) async {
    calls.add('start ${formatReminderTimes(times)}');
    await hold?.future;
    calls.add('done ${formatReminderTimes(times)}');
    scheduled = times;
  }

  @override
  Future<void> cancelAll() async {
    calls.add('cancel');
    scheduled = null;
  }

  @override
  set onTap(VoidCallback? f) => tap = f;

  @override
  Future<bool> launchedFromReminder() async => false;
}
