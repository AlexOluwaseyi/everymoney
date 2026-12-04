import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/cycle_repository.dart';

/// Starts a cycle and shows "New cycle started · Undo".
/// Takes the repository and messenger rather than `ref`/`context`, so it can
/// still run after the screen that called it has closed.
Future<bool> startCycleWithUndo(CycleRepository repo, ScaffoldMessengerState messenger, DateTime at) async {
  try {
    final id = await repo.startNew(at);
    messenger.showSnackBar(SnackBar(
      content: Text('New cycle started ${fmtDate(at)}, ${fmtTime(at)}'),
      // An action makes a snackbar stay until dismissed; let Undo time out
      // instead of covering the bottom of every screen.
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: () => repo.remove(id)),
    ));
    return true;
  } on CycleException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// Ends the running cycle without starting another, with "Undo".
Future<bool> endCycleWithUndo(CycleRepository repo, ScaffoldMessengerState messenger, Cycle open, DateTime at) async {
  try {
    await repo.endCurrent(at);
    messenger.showSnackBar(SnackBar(
      content: Text('Cycle ended ${fmtDate(at)}, ${fmtTime(at)}'),
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: () => repo.reopen(open.id)),
    ));
    return true;
  } on CycleException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// Asks when the new cycle starts (now, or earlier if salary landed while
/// you were away), then starts it.
Future<bool> showStartCycleDialog(BuildContext context, WidgetRef ref) async {
  final at = await showDialog<DateTime>(context: context, builder: (_) => const _CycleTimeDialog(ending: false));
  if (at == null || !context.mounted) return false;
  return startCycleWithUndo(ref.read(cycleRepositoryProvider), ScaffoldMessenger.of(context), at);
}

/// Asks when the running cycle ended (now, or earlier), then ends it
/// without starting a new one.
Future<bool> showEndCycleDialog(BuildContext context, WidgetRef ref) async {
  final open = runningCycle(ref.read(cyclesProvider).value ?? const []);
  if (open == null) return false;
  final at = await showDialog<DateTime>(context: context, builder: (_) => const _CycleTimeDialog(ending: true));
  if (at == null || !context.mounted) return false;
  return endCycleWithUndo(ref.read(cycleRepositoryProvider), ScaffoldMessenger.of(context), open, at);
}

class _CycleTimeDialog extends ConsumerStatefulWidget {
  const _CycleTimeDialog({required this.ending});

  /// Ending the running cycle, rather than starting a new one.
  final bool ending;

  @override
  ConsumerState<_CycleTimeDialog> createState() => _CycleTimeDialogState();
}

class _CycleTimeDialogState extends ConsumerState<_CycleTimeDialog> {
  DateTime _at = DateTime.now();
  bool _custom = false;

  Future<void> _pick() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _at,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      helpText: widget.ending ? 'When did this cycle end?' : 'When did the new cycle start?',
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_at));
    if (!mounted) return;
    setState(() {
      _custom = true;
      _at = DateTime(d.year, d.month, d.day, t?.hour ?? 0, t?.minute ?? 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cycles = ref.watch(cyclesProvider).value ?? const [];
    final last = cycles.lastOrNull;
    final open = runningCycle(cycles);
    final t = Theme.of(context);

    final (String title, String body, String action) = widget.ending
        ? (
            'End this cycle',
            'The cycle since ${fmtDate(open?.startAt ?? _at)} ends at this moment. '
                'No new cycle starts: entries after it count in no cycle until you start the next one.',
            'End cycle',
          )
        : last == null
            ? (
                'Start your first cycle',
                'Everything from this moment counts in the new cycle. Start one whenever your salary lands.',
                'Start cycle',
              )
            : open != null
                ? (
                    'Start a new cycle',
                    'The current cycle (since ${fmtDate(open.startAt)}) ends at this moment, '
                        'and everything after it counts in the new one.',
                    'Start cycle',
                  )
                : (
                    'Start a new cycle',
                    'The last cycle ended ${fmtDate(last.endAt!)}. Everything from this moment counts in the new one.',
                    'Start cycle',
                  );

    return AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(body),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(_custom ? '${fmtDate(_at)}, ${fmtTime(_at)}' : 'Right now'),
              subtitle: Text(widget.ending ? 'Ended earlier? Set when.' : 'Salary landed earlier? Set when.'),
              trailing: TextButton(onPressed: _pick, child: const Text('Change')),
            ),
          ),
          const SizedBox(height: 8),
          Text('You can undo this straight after.', style: t.textTheme.bodySmall),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          // "Right now" means the moment you press the button, not when the
          // dialog opened.
          onPressed: () => Navigator.pop(context, _custom ? _at : DateTime.now()),
          child: Text(action),
        ),
      ],
    );
  }
}
