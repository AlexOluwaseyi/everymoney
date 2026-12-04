import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../../data/providers.dart';
import '../records/records_screen.dart';
import 'start_cycle.dart';

/// The running cycle at a glance ("Day 9"), in every tab's app bar. Tapping
/// it opens a sheet to start the next cycle (which ends this one at the same
/// moment) or just end this one, so neither means a trip to More → Cycles.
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
      // Records should jump to the newest period, whichever tab this was done from.
      case _Next.start:
        if (await showStartCycleDialog(context, ref)) ref.read(selectedCycleProvider.notifier).select(null);
      case _Next.end:
        if (await showEndCycleDialog(context, ref)) ref.read(selectedCycleProvider.notifier).select(null);
      case _Next.manage:
        context.go('/more/cycles');
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = runningCycle(ref.watch(cyclesProvider).value ?? const []);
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

enum _Next { start, end, manage }

class _CycleSheet extends ConsumerWidget {
  const _CycleSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final cycles = ref.watch(cyclesProvider).value ?? const [];
    final last = cycles.lastOrNull;
    final open = runningCycle(cycles);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Pay cycle', style: t.textTheme.titleLarge),
            const SizedBox(height: 8),
            if (last == null)
              const Text('You haven’t started a cycle yet. Start one when your salary lands: '
                  'everything from that moment counts in it, until you start the next.')
            else if (open == null)
              Text('No cycle is running. The last one ended ${fmtDate(last.endAt!)}, ${fmtTime(last.endAt!)}. '
                  'Start a new one when your salary lands.')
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
              label: Text(last == null
                  ? 'Start my first cycle'
                  : open == null
                      ? 'Start a new cycle'
                      : 'End it & start the next'),
            ),
            if (open != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, _Next.end),
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('End it, start nothing yet'),
              ),
            ],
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
