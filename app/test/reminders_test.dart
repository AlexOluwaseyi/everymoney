import 'dart:async';
import 'dart:io';

import 'package:everyday_mo/core/reminders.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/prefs_repository.dart';
import 'package:everyday_mo/features/accounts/account_form.dart';
import 'package:everyday_mo/features/entries/entry_editor_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Future<void> oneAccount(AppDatabase db) => AccountRepository(db).create(
    name: 'Access', kind: AccountKind.bank, openingBalance: 0, openingAt: DateTime(2026), colorValue: 0);

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.text('More'));
  await settleWithDb(tester);
  await tester.tap(find.text('Settings'));
  await settleWithDb(tester);
}

void main() {
  group('times', () {
    test('missing means the defaults; empty means none', () {
      expect(parseReminderTimes(null), defaultReminderTimes);
      expect(parseReminderTimes(''), isEmpty);
    });

    test('read sorted, without repeats or nonsense, and written back the same way', () {
      final times = parseReminderTimes('22:00, 7:05,12:00,22:00,25:00,oops');
      expect(times, [(hour: 7, minute: 5), (hour: 12, minute: 0), (hour: 22, minute: 0)]);
      expect(formatReminderTimes(times), '07:05,12:00,22:00');
    });

    test('the wording follows the time of day', () {
      expect(reminderMessage((hour: 12, minute: 0)).title, 'Midday check-in');
      expect(reminderMessage((hour: 17, minute: 0)).title, 'Evening check-in');
      expect(reminderMessage((hour: 22, minute: 0)).title, 'Before bed');
      expect(reminderMessage((hour: 8, minute: 30)).title, 'Morning check-in');
    });
  });

  group('screens', () {
    testWidgets('Records offers reminders once; turning them on schedules 12:00, 17:00 and 22:00', (tester) async {
      final fake = FakeReminders(supported: true);
      await pumpApp(tester, reminders: fake, seed: oneAccount);
      expect(find.text('Get a daily nudge?'), findsOneWidget);

      await tester.tap(find.text('Turn on reminders'));
      await settleWithDb(tester);
      expect(fake.permissionAsks, 1);
      expect(fake.scheduled, defaultReminderTimes);
      expect(find.text('Get a daily nudge?'), findsNothing);
    });

    testWidgets('Not now hides the offer and schedules nothing', (tester) async {
      final fake = FakeReminders(supported: true);
      await pumpApp(tester, reminders: fake, seed: oneAccount);
      await tester.tap(find.text('Not now'));
      await settleWithDb(tester);
      expect(find.text('Get a daily nudge?'), findsNothing);
      expect((fake.permissionAsks, fake.scheduled), (0, null));
    });

    testWidgets('blocked notifications: says how to fix it, stays off', (tester) async {
      final fake = FakeReminders(supported: true, allow: false);
      await pumpApp(tester, reminders: fake, seed: oneAccount);
      await tester.tap(find.text('Turn on reminders'));
      await settleWithDb(tester);
      expect(find.textContaining('Allow them in your phone’s settings'), findsOneWidget);
      expect(fake.scheduled, isNull);
      expect(find.text('Get a daily nudge?'), findsOneWidget);
    });

    testWidgets('Settings: remove a time, add one, go back to the defaults, switch off', (tester) async {
      final fake = FakeReminders(supported: true);
      await pumpApp(tester, reminders: fake, seed: (db) => PrefsRepository(db).set(remindersKey, 'on'));
      expect(fake.scheduled, defaultReminderTimes); // scheduled again on every start

      await tester.tap(find.text('More'));
      await settleWithDb(tester);
      await tester.tap(find.text('Settings'));
      await settleWithDb(tester);

      await tester.tap(find.byTooltip('Remove this reminder').last); // 22:00
      await settleWithDb(tester);
      expect(fake.scheduled, [(hour: 12, minute: 0), (hour: 17, minute: 0)]);

      await tester.tap(find.text('Add a time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // the picker starts at 20:00
      await settleWithDb(tester);
      expect(fake.scheduled, [(hour: 12, minute: 0), (hour: 17, minute: 0), (hour: 20, minute: 0)]);

      await tester.tap(find.textContaining('Back to 12:00'));
      await settleWithDb(tester);
      expect(fake.scheduled, defaultReminderTimes);

      await tester.tap(find.text('Remind me to record my day'));
      await settleWithDb(tester);
      expect(fake.scheduled, isNull);
    });

    testWidgets('tapping a reminder opens a new entry', (tester) async {
      final fake = FakeReminders(supported: true);
      await pumpApp(tester, reminders: fake, seed: oneAccount);
      fake.tap!();
      await settleWithDb(tester);
      expect(find.text('New entry'), findsOneWidget);
    });

    testWidgets('on the web, Settings explains reminders need the phone app', (tester) async {
      await pumpApp(tester); // FakeReminders(supported: false), like a browser
      await tester.tap(find.text('More'));
      await settleWithDb(tester);
      await tester.tap(find.text('Settings'));
      await settleWithDb(tester);
      expect(find.text('Reminders work in the phone app'), findsOneWidget);
    });

    testWidgets('without exact timing, Settings offers Arrive on time', (tester) async {
      final fake = FakeReminders(supported: true, exact: false);
      await pumpApp(tester, reminders: fake, seed: (db) => PrefsRepository(db).set(remindersKey, 'on'));
      await tester.tap(find.text('More'));
      await settleWithDb(tester);
      await tester.tap(find.text('Settings'));
      await settleWithDb(tester);
      expect(find.text('Arrive on time'), findsOneWidget);
      await tester.tap(find.text('Allow'));
      await settleWithDb(tester);
      expect(fake.exactAsks, 1);
    });

    testWidgets('tapping a reminder during an entry keeps that entry, and opens no second one', (tester) async {
      final fake = FakeReminders(supported: true);
      await pumpApp(tester, reminders: fake, seed: oneAccount);
      fake.tap!();
      await settleWithDb(tester);
      await tapKey(tester, '5');
      fake.tap!();
      await settleWithDb(tester);
      expect(find.byType(EntryEditorScreen, skipOffstage: false), findsOneWidget);
      expect(find.text('5'), findsNWidgets(2)); // the key, and the amount typed
    });

    testWidgets('tapping a reminder with no account asks for one first', (tester) async {
      final fake = FakeReminders(supported: true);
      await pumpApp(tester, reminders: fake);
      fake.tap!();
      await settleWithDb(tester);
      expect(find.byType(EntryEditorScreen), findsNothing);
      expect(find.byType(AccountForm), findsOneWidget);
    });

    testWidgets('notifications blocked later: Settings says so, until they are allowed again', (tester) async {
      final fake = FakeReminders(supported: true, allow: false);
      await pumpApp(tester, reminders: fake, seed: (db) => PrefsRepository(db).set(remindersKey, 'on'));
      await openSettings(tester);
      expect(find.text('Notifications are blocked'), findsOneWidget);
      await tester.tap(find.text('Allow'));
      expect(fake.settingsOpens, 1);

      // Allowed in the phone's settings, then back to the app.
      fake
        ..allow = true
        ..calls.clear();
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await settleWithDb(tester);
      expect(find.text('Notifications are blocked'), findsNothing);
      expect(fake.calls, ['start 12:00,17:00,22:00', 'done 12:00,17:00,22:00']);
    });

    testWidgets('picking a time that is already set says so and changes nothing', (tester) async {
      final fake = FakeReminders(supported: true);
      await pumpApp(tester, reminders: fake, seed: (db) async {
        await PrefsRepository(db).set(remindersKey, 'on');
        await PrefsRepository(db).set(reminderTimesKey, '12:00,20:00');
      });
      await openSettings(tester);
      await tester.tap(find.text('Add a time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // the picker starts at 20:00
      await settleWithDb(tester);
      expect(find.textContaining('You already have a reminder at'), findsOneWidget);
      expect(fake.scheduled, [(hour: 12, minute: 0), (hour: 20, minute: 0)]);
    });

    testWidgets('keeping the same time when changing one is not a repeat', (tester) async {
      final fake = FakeReminders(supported: true);
      await pumpApp(tester, reminders: fake, seed: (db) => PrefsRepository(db).set(remindersKey, 'on'));
      await openSettings(tester);
      await tester.tap(find.byTooltip('Change this time').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await settleWithDb(tester);
      expect(find.textContaining('You already have a reminder at'), findsNothing);
      expect(fake.scheduled, defaultReminderTimes);
    });

    testWidgets('quick changes reach the phone one at a time, and the last one wins', (tester) async {
      final hold = Completer<void>();
      final fake = FakeReminders(supported: true)..hold = hold;
      await pumpApp(tester, reminders: fake, seed: (db) => PrefsRepository(db).set(remindersKey, 'on'));
      await openSettings(tester);
      await tester.tap(find.byTooltip('Remove this reminder').last);
      await settleWithDb(tester);
      await tester.tap(find.text('Remind me to record my day')); // off
      await settleWithDb(tester);
      expect(fake.calls, ['start 12:00,17:00,22:00']); // the rest waits

      hold.complete();
      await settleWithDb(tester);
      expect(fake.calls, ['start 12:00,17:00,22:00', 'done 12:00,17:00,22:00', 'cancel']);
      expect(fake.scheduled, isNull);
    });

    testWidgets('if the phone refuses once, the next change still goes through', (tester) async {
      final hold = Completer<void>();
      final fake = FakeReminders(supported: true)..hold = hold;
      await pumpApp(tester, reminders: fake, seed: (db) => PrefsRepository(db).set(remindersKey, 'on'));
      hold.completeError(PlatformException(code: 'Error 1'));
      await settleWithDb(tester);
      expect(fake.scheduled, isNull);

      fake.hold = null;
      await openSettings(tester);
      await tester.tap(find.byTooltip('Remove this reminder').last);
      await settleWithDb(tester);
      expect(fake.scheduled, [(hour: 12, minute: 0), (hour: 17, minute: 0)]);
    });
  });

  group('iPhone', () {
    final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
    const timezone = MethodChannel('flutter_timezone');
    late List<MethodCall> calls;
    late String zone;

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      IOSFlutterLocalNotificationsPlugin.registerWith();
      calls = [];
      zone = 'Africa/Lagos';
      messenger.setMockMethodCallHandler(plugin, (call) async {
        calls.add(call);
        return switch (call.method) {
          'initialize' => true,
          'checkPermissions' => {'isEnabled': false},
          _ => null,
        };
      });
      messenger.setMockMethodCallHandler(timezone, (_) async => {'identifier': zone});
    });
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(plugin, null);
      messenger.setMockMethodCallHandler(timezone, null);
    });

    test('scheduling again uses the time zone the phone is in now', () async {
      final service = LocalReminderService();
      List<Object?> zones() => [
            for (final c in calls)
              if (c.method == 'zonedSchedule') (c.arguments as Map)['timeZoneName'],
          ];
      await service.schedule([(hour: 12, minute: 0)]);
      zone = 'Europe/London';
      await service.schedule([(hour: 12, minute: 0)]);
      expect(zones(), ['Africa/Lagos', 'Europe/London']);
    });

    test('reads whether notifications are allowed', () async {
      expect(await LocalReminderService().notificationsAllowed(), isFalse);
    });

    // Nothing in Dart can check this: without it, iOS hides reminders while
    // the app is open, and tapping one doesn't open a new entry.
    test('the app delegate receives notifications', () {
      expect(File('ios/Runner/AppDelegate.swift').readAsStringSync(),
          contains('UNUserNotificationCenter.current().delegate = self'));
    });
  });
}
