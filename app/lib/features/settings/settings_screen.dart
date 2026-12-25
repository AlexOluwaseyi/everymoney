import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/providers.dart';
import '../reminders/reminders.dart';

/// Reminders, appearance and currency. Both are stored in Prefs and applied by
/// main.dart, so changing them updates the whole app straight away.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final prefs = ref.watch(prefsProvider).value ?? const {};
    final repo = ref.read(prefsRepositoryProvider);
    final theme = prefs['themeMode'] ?? 'system';
    final currency = prefs['currency'] ?? 'NGN';

    Widget header(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Text(s, style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.primary)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          header('Daily reminders'),
          const ReminderSettings(),
          header('Appearance'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'system', label: Text('Like my phone'), icon: Icon(Icons.brightness_auto_outlined)),
                ButtonSegment(value: 'light', label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                ButtonSegment(value: 'dark', label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
              ],
              selected: {theme},
              onSelectionChanged: (s) => s.first == 'system' ? repo.remove('themeMode') : repo.set('themeMode', s.first),
            ),
          ),
          header('Currency'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownMenu<String>(
              expandedInsets: EdgeInsets.zero,
              initialSelection: currency,
              label: const Text('Show amounts in'),
              onSelected: (c) {
                if (c != null) repo.set('currency', c);
              },
              dropdownMenuEntries: [
                for (final MapEntry(key: code, value: name) in Money.currencies.entries)
                  DropdownMenuEntry(value: code, label: '$name ($code)'),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'This changes the symbol shown. Amounts are not converted: '
              'pick the currency your records are in.',
              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
