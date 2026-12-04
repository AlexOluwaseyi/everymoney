import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../data/providers.dart';
import '../cycles/cycle_button.dart';

/// Everything that isn't a main tab.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cycles = ref.watch(cyclesProvider).value ?? const [];
    final open = runningCycle(cycles);
    return Scaffold(
      appBar: AppBar(title: const Text('More'), actions: const [CycleButton()]),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.loop),
            title: const Text('Cycles'),
            subtitle: Text(open != null
                ? 'Current: ${cycleLabel(open)}'
                : cycles.isEmpty
                    ? 'Not started yet'
                    : 'No cycle running'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/more/cycles'),
          ),
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('Goals'),
            subtitle: const Text('Save towards a target, cycle by cycle'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/more/goals'),
          ),
          ListTile(
            leading: const Icon(Icons.show_chart),
            title: const Text('Investments'),
            subtitle: const Text('What you put in, what it’s worth, gains and losses'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/more/investments'),
          ),
          ListTile(
            leading: const Icon(Icons.sell_outlined),
            title: const Text('Categories'),
            subtitle: const Text('Add, rename, recolour or archive'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/more/categories'),
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            subtitle: const Text('Reminders, theme and currency'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/more/settings'),
          ),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Data & backup'),
            subtitle: const Text('Back up, restore, import from the old app or your bank'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/more/data'),
          ),
        ],
      ),
    );
  }
}
