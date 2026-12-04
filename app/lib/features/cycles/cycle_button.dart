import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../data/providers.dart';
import '../records/records_screen.dart';
import 'start_cycle.dart';

/// The running cycle at a glance ("Day 9"), in every tab's app bar. Tapping
/// it opens a sheet to start the next cycle, which ends this one at the same
/// moment, so salary day never means a trip to More → Cycles.
class CycleButton extends ConsumerWidget {
  const CycleButton({super.key});

  Future<void> _openSheet(BuildContext context, WidgetRef ref) async {
    final next = await showModalBottomSheet<_Next>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _CycleSheet(),
    );
    if (!context.mounted) return;
    switch (next) {
      case _Next.start:
        // Records should jump to the new cycle, whichever tab you started it from.
        if (await showStartCycleDialog(context, ref)) ref.read(selectedCycleProvider.notifier).select(null);
      case _Next.manage:
        context.go('/more/cycles');
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(cyclesProvider).value?.lastOrNull;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: TextButton.icon(
        key: const ValueKey('cycle-button'),
        onPressed: () => _openSheet(context, ref),
        icon: const Icon(Icons.loop, size: 18),
        label: Text(open == null ? 'No cycle' : 'Day ${cycleDayNumber(open)}'),
      ),
    );
  }
}

enum _Next { start, manage }

class _CycleSheet extends ConsumerWidget {
  const _CycleSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final open = ref.watch(cyclesProvider).value?.lastOrNull;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Pay cycle', style: t.textTheme.titleLarge),
            const SizedBox(height: 8),
            if (open == null)
              const Text('You haven’t started a cycle yet. Start one when your salary lands: '
                  'everything from that moment counts in it, until you start the next.')
            else ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: t.colorScheme.primary,
                  foregroundColor: t.colorScheme.onPrimary,
                  child: const Icon(Icons.loop),
                ),
                title: Text(cycleLabel(open)),
                subtitle: Text(cycleDetail(open)),
              ),
              Text(
                'Starting the next cycle ends this one at the same moment, so nothing falls between them.',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, _Next.start),
              icon: const Icon(Icons.restart_alt),
              label: Text(open == null ? 'Start my first cycle' : 'End it & start the next'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context, _Next.manage),
              child: const Text('See all cycles'),
            ),
          ],
        ),
      ),
    );
  }
}
