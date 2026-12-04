import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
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

/// Asks when the new cycle starts (now, or earlier if salary landed while
/// you were away), then starts it.
Future<bool> showStartCycleDialog(BuildContext context, WidgetRef ref) async {
  final at = await showDialog<DateTime>(context: context, builder: (_) => const _StartCycleDialog());
  if (at == null || !context.mounted) return false;
  return startCycleWithUndo(ref.read(cycleRepositoryProvider), ScaffoldMessenger.of(context), at);
}

class _StartCycleDialog extends ConsumerStatefulWidget {
  const _StartCycleDialog();

  @override
  ConsumerState<_StartCycleDialog> createState() => _StartCycleDialogState();
}

class _StartCycleDialogState extends ConsumerState<_StartCycleDialog> {
  DateTime _at = DateTime.now();
  bool _custom = false;

  Future<void> _pick() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _at,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      helpText: 'When did the new cycle start?',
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
    final open = cycles.lastOrNull;
    final t = Theme.of(context);
    return AlertDialog(
      title: Text(open == null ? 'Start your first cycle' : 'Start a new cycle'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            open == null
                ? 'Everything from this moment counts in the new cycle. Start one whenever your salary lands.'
                : 'The current cycle (since ${fmtDate(open.startAt)}) ends at this moment, and everything after it counts in the new one.',
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(_custom ? '${fmtDate(_at)}, ${fmtTime(_at)}' : 'Right now'),
              subtitle: const Text('Salary landed earlier? Set when.'),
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
          child: const Text('Start cycle'),
        ),
      ],
    );
  }
}
