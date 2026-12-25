import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// A time of day for a reminder.
typedef ReminderTime = ({int hour, int minute});

/// Prefs keys. `reminders` is "on", "off", or missing (never asked).
const remindersKey = 'reminders';
const reminderTimesKey = 'reminderTimes';

/// Midday, after work, before bed.
const defaultReminderTimes = <ReminderTime>[
  (hour: 12, minute: 0),
  (hour: 17, minute: 0),
  (hour: 22, minute: 0),
];

/// "12:00,17:00,22:00" → times, sorted, without repeats. Missing or
/// unreadable → the defaults; an empty string → none.
List<ReminderTime> parseReminderTimes(String? s) {
  if (s == null) return defaultReminderTimes;
  final out = <ReminderTime>{};
  for (final part in s.split(',')) {
    final m = RegExp(r'^\s*(\d{1,2}):(\d{2})\s*$').firstMatch(part);
    if (m == null) continue;
    final h = int.parse(m[1]!), min = int.parse(m[2]!);
    if (h < 24 && min < 60) out.add((hour: h, minute: min));
  }
  return out.toList()..sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
}

String formatReminderTimes(Iterable<ReminderTime> times) =>
    times.map((t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}').join(',');

/// What a reminder says, by time of day.
({String title, String body}) reminderMessage(ReminderTime t) => switch (t.hour) {
      < 12 => (title: 'Morning check-in', body: 'Spent or received anything yet today? Tap to add it.'),
      < 16 => (title: 'Midday check-in', body: 'Anything spent or received this morning? Tap to add it.'),
      < 20 => (title: 'Evening check-in', body: 'Add today’s income and expenses while you remember.'),
      _ => (title: 'Before bed', body: 'Record today’s money so tomorrow starts straight.'),
    };

/// Schedules the daily reminders on the phone. Swapped for a fake in tests.
abstract class ReminderService {
  /// False on the web: a browser can't show reminders once the tab is closed.
  bool get supported;

  /// Asks for permission to show notifications. True if allowed.
  Future<bool> requestPermission();

  /// Whether the phone lets this app show notifications now. It can be turned
  /// off in the phone's settings after reminders were switched on.
  Future<bool> notificationsAllowed();

  /// Opens the phone's notification settings for this app.
  Future<void> openNotificationSettings();

  /// Replaces every scheduled reminder with one a day at each of [times].
  Future<void> schedule(List<ReminderTime> times);

  Future<void> cancelAll();

  /// Whether reminders can arrive at the exact minute. Without that, Android
  /// may deliver them up to an hour late.
  Future<bool> canBeExact();

  /// Opens the phone's setting that allows exact timing.
  Future<void> requestExact();

  /// Called when someone taps a reminder (while the app is open or not).
  set onTap(VoidCallback? f);

  /// True if the app was just opened by tapping a reminder.
  Future<bool> launchedFromReminder();
}

class LocalReminderService implements ReminderService {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;
  VoidCallback? _onTap;

  @override
  set onTap(VoidCallback? f) => _onTap = f;

  @override
  bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// Reminders fire at a wall-clock time ("5pm here"), so the scheduler needs
  /// the phone's time zone, not just UTC. Read every time, because the app can
  /// stay open in the background while its owner travels.
  Future<void> _useLocalTimeZone() async {
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Africa/Lagos'));
    }
  }

  Future<void> _init() async {
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_notify'),
        // Ask on iOS only when reminders are switched on, not at launch.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (_) => _onTap?.call(),
    );
  }

  Future<void> get _initialized => _ready ??= _init();

  @override
  Future<bool> requestPermission() async {
    await _initialized;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> notificationsAllowed() async {
    await _initialized;
    if (_android case final android?) return await android.areNotificationsEnabled() ?? true;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return (await ios?.checkPermissions())?.isEnabled ?? true;
  }

  @override
  Future<void> openNotificationSettings() async {
    await _initialized;
    await _plugin.openAppNotificationSettings();
  }

  @override
  Future<bool> canBeExact() async {
    await _initialized;
    // iOS always delivers on time; Android needs the alarm permission.
    return await _android?.canScheduleExactNotifications() ?? true;
  }

  @override
  Future<void> requestExact() async {
    await _initialized;
    await _android?.requestExactAlarmsPermission();
  }

  @override
  Future<void> schedule(List<ReminderTime> times) async {
    await _initialized;
    await _useLocalTimeZone();
    await _plugin.cancelAll();
    // On the minute if allowed; otherwise Android may batch it up to an hour
    // later, which is still better than no reminder.
    final mode = await canBeExact() ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
    final now = tz.TZDateTime.now(tz.local);
    for (final (i, t) in times.indexed) {
      var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, t.hour, t.minute);
      if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
      final msg = reminderMessage(t);
      await _plugin.zonedSchedule(
        id: 100 + i,
        title: msg.title,
        body: msg.body,
        scheduledDate: at,
        payload: 'add',
        // Repeat every day at this time.
        matchDateTimeComponents: DateTimeComponents.time,
        androidScheduleMode: mode,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'daily_reminders',
            'Daily reminders',
            channelDescription: 'A nudge to record the day’s income and expenses',
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await _initialized;
    await _plugin.cancelAll();
  }

  @override
  Future<bool> launchedFromReminder() async {
    await _initialized;
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp ?? false;
  }
}
