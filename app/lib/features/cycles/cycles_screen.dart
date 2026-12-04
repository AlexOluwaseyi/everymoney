import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/cycle_repository.dart';
import '../entries/entry_list.dart';
import 'start_cycle.dart';

/// Every cycle, newest first, with ways to fix mistakes: move a start time
/// or remove a cycle (merging it into the one before).
class CyclesScreen extends ConsumerWidget {
  const CyclesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cycles = ref.watch(cyclesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Cycles')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-cycles',
        onPressed: () => showStartCycleDialog(context, ref),
        icon: const Icon(Icons.play_arrow),
        label: const Text('Start new cycle'),
      ),
      body: cycles.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyHint(
              icon: Icons.loop,
              text: 'No cycles yet. Start one when your salary lands: everything from that moment counts in it, '
                  'until you start the next.',
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              for (final (i, c) in list.indexed.toList().reversed) ...[
                if (c.endAt != null) _GapTile(from: c.endAt!, to: i + 1 < list.length ? list[i + 1].startAt : null),
                _CycleTile(
                  c,
                  number: i + 1,
                  isFirst: i == 0,
                  joinsPrevious: i > 0 && (list[i - 1].endAt?.isAtSameMomentAs(c.startAt) ?? false),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

enum _Action { end, moveStart, moveEnd, remove, unlock }

class _CycleTile extends ConsumerWidget {
  const _CycleTile(this.cycle, {required this.number, required this.isFirst, required this.joinsPrevious});
  final Cycle cycle;
  final int number;
  final bool isFirst;

  /// The cycle before ended at the moment this one started (no gap).
  final bool joinsPrevious;

  /// Asks for a date and time, then runs [move] with it.
  Future<void> _move(
    BuildContext context,
    DateTime initial,
    String help,
    Future<void> Function(DateTime) move,
  ) async {
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      helpText: help,
    );
    if (d == null || !context.mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (!context.mounted) return;
    try {
      await move(DateTime(d.year, d.month, d.day, t?.hour ?? 0, t?.minute ?? 0));
    } on CycleException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove cycle $number?'),
        content: Text(isFirst
            ? 'Its entries will count as “before your first cycle”. Nothing is deleted.'
            : joinsPrevious
                ? 'It merges into the cycle before, which will run until this one ended. Nothing is deleted.'
                : 'Its time becomes part of the gap between cycles. Nothing is deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(cycleRepositoryProvider).remove(cycle.id);
    } on CycleException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = cycle.endAt == null;
    final t = Theme.of(context);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: open ? t.colorScheme.primary : t.colorScheme.surfaceContainerHighest,
        foregroundColor: open ? t.colorScheme.onPrimary : t.colorScheme.onSurfaceVariant,
        child: Text('$number'),
      ),
      title: Row(
        children: [
          Flexible(child: Text(cycleLabel(cycle))),
          if (cycle.reconciledAt != null) ...[
            const SizedBox(width: 6),
            Tooltip(message: 'Books balanced', child: Icon(Icons.verified_outlined, size: 18, color: t.colorScheme.primary)),
          ],
        ],
      ),
      subtitle: Text(open
          ? cycleDetail(cycle)
          : '${cycleDetail(cycle)} · ${fmtDate(cycle.startAt)}, ${fmtTime(cycle.startAt)} → ${fmtDate(cycle.endAt!)}, ${fmtTime(cycle.endAt!)}'),
      trailing: PopupMenuButton<_Action>(
        tooltip: 'Cycle options',
        onSelected: (a) => switch (a) {
          _Action.end => showEndCycleDialog(context, ref),
          _Action.moveStart => _move(context, cycle.startAt, 'When did cycle $number start?',
              (at) => ref.read(cycleRepositoryProvider).moveStart(cycle.id, at)),
          _Action.moveEnd => _move(context, cycle.endAt!, 'When did cycle $number end?',
              (at) => ref.read(cycleRepositoryProvider).moveEnd(cycle.id, at)),
          _Action.remove => _remove(context, ref),
          _Action.unlock => ref.read(booksRepositoryProvider).unlock(cycle.id),
        },
        itemBuilder: (_) => [
          if (open) const PopupMenuItem(value: _Action.end, child: Text('End cycle')),
          const PopupMenuItem(value: _Action.moveStart, child: Text('Change start time')),
          if (!open) const PopupMenuItem(value: _Action.moveEnd, child: Text('Change end time')),
          const PopupMenuItem(value: _Action.remove, child: Text('Remove')),
          if (cycle.reconciledAt != null) const PopupMenuItem(value: _Action.unlock, child: Text('Unlock books')),
        ],
      ),
    );
  }
}

/// Time after a cycle that was ended on its own, before the next began.
class _GapTile extends StatelessWidget {
  const _GapTile({required this.from, this.to});
  final DateTime from;

  /// Null while no cycle has started since.
  final DateTime? to;

  @override
  Widget build(BuildContext context) {
    if (to != null && !to!.isAfter(from)) return const SizedBox.shrink(); // back to back
    final t = Theme.of(context);
    final muted = t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant);
    return ListTile(
      dense: true,
      leading: const SizedBox(width: 40, child: Icon(Icons.pause_circle_outline, size: 18)),
      title: Text(to == null ? 'No cycle running' : 'No cycle', style: muted),
      subtitle: Text(
        to == null
            ? 'Since ${fmtDate(from)}, ${fmtTime(from)}'
            : '${fmtDate(from)}, ${fmtTime(from)} → ${fmtDate(to!)}, ${fmtTime(to!)}',
        style: muted,
      ),
    );
  }
}
