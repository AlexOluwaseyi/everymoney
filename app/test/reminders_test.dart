import 'package:everyday_mo/core/reminders.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/repositories/account_repository.dart';
import 'package:everyday_mo/data/repositories/prefs_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Future<void> oneAccount(AppDatabase db) => AccountRepository(db).create(
    name: 'Access', kind: AccountKind.bank, openingBalance: 0, openingAt: DateTime(2026), colorValue: 0);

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
  });
}
