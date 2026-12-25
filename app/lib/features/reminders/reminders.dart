import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_links.dart';
import '../../core/reminders.dart';
import '../../data/providers.dart';
import '../links/app_links.dart';

/// The phone's reminder scheduler. Tests swap in a fake.
final reminderServiceProvider = Provider<ReminderService>((_) => LocalReminderService());

/// Whether reminders can arrive at the exact minute (see [ReminderService.canBeExact]).
final exactRemindersProvider = FutureProvider.autoDispose<bool>((ref) => ref.watch(reminderServiceProvider).canBeExact());

/// Whether the phone still lets the app show notifications (see
/// [ReminderService.notificationsAllowed]).
final notificationsAllowedProvider =
    FutureProvider.autoDispose<bool>((ref) => ref.watch(reminderServiceProvider).notificationsAllowed());

/// Turns reminders on: asks the phone for permission first. Returns false
/// (and says why) if notifications are blocked.
Future<bool> turnOnReminders(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final allowed = await ref.read(reminderServiceProvider).requestPermission();
  if (!allowed) {
    messenger.showSnackBar(const SnackBar(
      content: Text('Notifications are turned off for EveryDay Mo. Allow them in your phone’s settings, then try again.'),
    ));
    return false;
  }
  await ref.read(prefsRepositoryProvider).set(remindersKey, 'on');
  return true;
}

/// Keeps the phone's scheduled reminders in step with the settings, and
/// opens a new entry when a reminder is tapped. Wraps the app.
class ReminderSync extends ConsumerStatefulWidget {
  const ReminderSync({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<ReminderSync> createState() => _ReminderSyncState();
}

class _ReminderSyncState extends ConsumerState<ReminderSync> {
  /// What was last sent to the phone, so it's only rescheduled on a change.
  String? _applied;

  /// The change being sent to the phone now. The next one waits for it.
  Future<void> _sending = Future.value();

  /// Back in the app (perhaps from the phone's settings, where exact timing
  /// or notifications may have been allowed or blocked): schedule again, and
  /// check both again.
  AppLifecycleListener? _lifecycle;

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final service = ref.read(reminderServiceProvider);
    if (!service.supported) return;
    service.onTap = _openNewEntry;
    service.launchedFromReminder().then((yes) {
      if (yes) _openNewEntry();
    });
    _lifecycle = AppLifecycleListener(onResume: () {
      ref.invalidate(exactRemindersProvider);
      ref.invalidate(notificationsAllowedProvider);
      _applied = null;
      if (ref.read(prefsProvider).value case final prefs?) _sync(prefs);
    });
    // fireImmediately: settings may already be loaded when this starts.
    ref.listenManual(prefsProvider, (_, next) {
      if (next.value case final prefs?) _sync(prefs);
    }, fireImmediately: true);
  }

  void _openNewEntry() => appLinkInbox.add(AppLink.newEntry);

  void _sync(Map<String, String> prefs) {
    final service = ref.read(reminderServiceProvider);
    if (!service.supported) return;
    final on = prefs[remindersKey] == 'on';
    final times = parseReminderTimes(prefs[reminderTimesKey]);
    final want = on ? formatReminderTimes(times) : 'off';
    if (want == _applied) return;
    _applied = want;
    // Scheduled again on every start too: that also picks up a new time zone.
    // One at a time: scheduling takes several steps, and two running together
    // could leave a removed reminder behind.
    _sending = _sending.then((_) async {
      if (want != _applied) return; // Changed again while waiting.
      try {
        await (on && times.isNotEmpty ? service.schedule(times) : service.cancelAll());
      } catch (e) {
        // For example, iOS refuses while notifications are blocked. Settings
        // says so, and coming back to the app tries again.
        debugPrint('Could not update reminders: $e');
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Settings → Daily reminders.
class ReminderSettings extends ConsumerWidget {
  const ReminderSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final muted = t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant);
    if (!ref.watch(reminderServiceProvider).supported) {
      return ListTile(
        leading: const Icon(Icons.notifications_off_outlined),
        title: const Text('Reminders work in the phone app'),
        subtitle: const Text('A browser can’t show them once the page is closed. Install the phone app to get a '
            'nudge to record your day.'),
      );
    }
    final prefs = ref.watch(prefsProvider).value ?? const {};
    final repo = ref.read(prefsRepositoryProvider);
    final on = prefs[remindersKey] == 'on';
    final times = parseReminderTimes(prefs[reminderTimesKey]);
    void save(List<ReminderTime> next) => repo.set(reminderTimesKey, formatReminderTimes(next));

    Future<void> pick({ReminderTime? replacing}) async {
      final messenger = ScaffoldMessenger.of(context);
      final picked = await showTimePicker(
        context: context,
        initialTime: replacing == null
            ? const TimeOfDay(hour: 20, minute: 0)
            : TimeOfDay(hour: replacing.hour, minute: replacing.minute),
        helpText: replacing == null ? 'Add a reminder at' : 'Move this reminder to',
      );
      if (picked == null || !context.mounted) return;
      final time = (hour: picked.hour, minute: picked.minute);
      if (time == replacing) return;
      if (times.contains(time)) {
        messenger.showSnackBar(SnackBar(content: Text('You already have a reminder at ${picked.format(context)}.')));
        return;
      }
      save([
        for (final x in times)
          if (x != replacing) x,
        time,
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.notifications_outlined),
          title: const Text('Remind me to record my day'),
          subtitle: const Text('A nudge to add the day’s income and expenses'),
          value: on,
          onChanged: (v) => v ? turnOnReminders(context, ref) : repo.set(remindersKey, 'off'),
        ),
        if (on)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final x in times)
                      InputChip(
                        avatar: const Icon(Icons.schedule, size: 18),
                        label: Text(TimeOfDay(hour: x.hour, minute: x.minute).format(context)),
                        tooltip: 'Change this time',
                        onPressed: () => pick(replacing: x),
                        deleteButtonTooltipMessage: 'Remove this reminder',
                        onDeleted: () => save([for (final y in times) if (y != x) y]),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 18),
                      label: const Text('Add a time'),
                      onPressed: pick,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  times.isEmpty
                      ? 'No times set, so no reminders. Add a time above.'
                      : 'Tap a time to change it. Tapping a reminder opens a new entry.',
                  style: muted,
                ),
                if (formatReminderTimes(times) != formatReminderTimes(defaultReminderTimes))
                  TextButton(
                    onPressed: () => save(defaultReminderTimes),
                    child: Text('Back to ${_spoken(context, defaultReminderTimes)}'),
                  ),
              ],
            ),
          ),
        if (on && ref.watch(notificationsAllowedProvider).value == false)
          ListTile(
            leading: const Icon(Icons.notifications_off_outlined),
            title: const Text('Notifications are blocked'),
            subtitle: const Text('Reminders can’t arrive until you allow them in your phone’s settings.'),
            trailing: TextButton(
              onPressed: () => ref.read(reminderServiceProvider).openNotificationSettings(),
              child: const Text('Allow'),
            ),
          ),
        if (on && ref.watch(exactRemindersProvider).value == false)
          ListTile(
            leading: const Icon(Icons.alarm_on_outlined),
            title: const Text('Arrive on time'),
            subtitle: const Text('Android can deliver reminders up to an hour late. Allow exact timing so they '
                'arrive at the minute you set.'),
            trailing: TextButton(
              onPressed: () => ref.read(reminderServiceProvider).requestExact(),
              child: const Text('Allow'),
            ),
          ),
      ],
    );
  }
}

/// Shown once on Records: offers reminders, without asking for permission
/// before the person has seen the app.
class ReminderOffer extends ConsumerWidget {
  const ReminderOffer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsProvider).value;
    if (prefs == null || prefs.containsKey(remindersKey) || !ref.watch(reminderServiceProvider).supported) {
      return const SizedBox.shrink();
    }
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Icon(Icons.notifications_outlined, color: t.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(child: Text('Get a daily nudge?', style: t.textTheme.titleSmall)),
              ]),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 36, right: 8),
                child: Text(
                  'A reminder at ${_spoken(context, defaultReminderTimes)} to add what you spent and received. '
                  'Change the times in Settings.',
                  style: t.textTheme.bodyMedium,
                ),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => ref.read(prefsRepositoryProvider).set(remindersKey, 'off'),
                    child: const Text('Not now'),
                  ),
                  FilledButton.tonal(
                    onPressed: () => turnOnReminders(context, ref),
                    child: const Text('Turn on reminders'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "12:00 PM, 5:00 PM and 10:00 PM" (or "12:00, 17:00 and 22:00"), in the
/// phone's own clock style, to match the time chips.
String _spoken(BuildContext context, List<ReminderTime> times) {
  final s = [for (final t in times) TimeOfDay(hour: t.hour, minute: t.minute).format(context)];
  return s.length < 2 ? s.join() : '${s.sublist(0, s.length - 1).join(', ')} and ${s.last}';
}
