import 'package:intl/intl.dart';

import '../data/db/app_database.dart';
import 'dates.dart';

/// A stretch of time Records can show. It is a Dart *record*, so two periods
/// with the same fields are equal, which Riverpod needs to reuse queries.
///
/// - A cycle: `cycleId` set. Entries pinned to that cycle count, plus
///   unpinned entries whose time falls in `[start, end)`.
/// - Anything else (a month, or "before your first cycle"): `cycleId` null,
///   unpinned entries in `[start, end)`. A null start or end means open-ended.
typedef Period = ({String? cycleId, DateTime? start, DateTime? end});

/// A period plus what to call it on screen.
class PeriodInfo {
  const PeriodInfo({required this.period, required this.label, required this.detail, this.cycle, this.isGap = false});
  final Period period;
  final String label;
  final String detail;
  final Cycle? cycle;

  /// Time after a cycle that was ended on its own, before the next one.
  final bool isGap;
  bool get isOpenCycle => cycle != null && cycle!.endAt == null;

  /// The time since the last cycle ended, when none is running. New entries
  /// land here, so Records treats it like the "current" period.
  bool get isAfterLastCycle => isGap && period.end == null;
}

/// Turns cycles (oldest first) into the list of periods Records steps
/// through. Adds "Before your first cycle" only if entries exist before it,
/// and a period for every gap after a cycle that was ended on its own.
List<PeriodInfo> cyclePeriods(List<Cycle> cycles, {DateTime? earliestEntry, DateTime? now}) {
  if (cycles.isEmpty) return const [];
  final first = cycles.first.startAt;
  return [
    if (earliestEntry != null && earliestEntry.isBefore(first))
      PeriodInfo(
        period: (cycleId: null, start: null, end: first),
        label: 'Before your first cycle',
        detail: 'Until ${fmtDate(first)}, ${fmtTime(first)}',
      ),
    for (final (i, c) in cycles.indexed) ...[
      PeriodInfo(
        period: (cycleId: c.id, start: c.startAt, end: c.endAt),
        label: cycleLabel(c, now: now),
        detail: cycleDetail(c, now: now),
        cycle: c,
      ),
      ?_gapAfter(cycles, i),
    ],
  ];
}

/// The stretch after cycle [i] that belongs to no cycle, if there is one.
PeriodInfo? _gapAfter(List<Cycle> cycles, int i) {
  final end = cycles[i].endAt;
  if (end == null) return null;
  final next = i + 1 < cycles.length ? cycles[i + 1].startAt : null;
  if (next != null && !next.isAfter(end)) return null; // back to back
  return PeriodInfo(
    period: (cycleId: null, start: end, end: next),
    label: next == null ? 'No cycle running' : 'Between cycles',
    detail: next == null
        ? 'Since the last cycle ended ${fmtDate(end)}, ${fmtTime(end)}'
        : '${fmtDate(end)}, ${fmtTime(end)} → ${fmtDate(next)}, ${fmtTime(next)}',
    isGap: true,
  );
}

/// The running cycle, or null if none is (never started, or the last one
/// was ended on its own).
Cycle? runningCycle(List<Cycle> cycles) {
  final last = cycles.lastOrNull;
  return last?.endAt == null ? last : null;
}

/// What to call a moment that falls in no cycle.
String outsideCyclesLabel(DateTime t, List<Cycle> cycles) =>
    cycles.isEmpty || t.isBefore(cycles.first.startAt) ? 'Before your first cycle' : 'Between cycles';

Period monthPeriod(DateTime month) => (cycleId: null, start: startOfMonth(month), end: addMonths(month, 1));

/// The cycle a moment falls in by time alone, or null if before them all.
Cycle? cycleAt(DateTime t, List<Cycle> cycles) {
  for (final c in cycles.reversed) {
    if (!t.isBefore(c.startAt) && (c.endAt == null || t.isBefore(c.endAt!))) return c;
  }
  return null;
}

String _short(DateTime d, DateTime now) => (d.year == now.year ? DateFormat('MMM d') : DateFormat('MMM d, y')).format(d);

/// "Since Nov 25" or "Oct 25 – Nov 24". A cycle ends at the moment the next
/// one starts, so the last day shown is the day just before that moment.
String cycleLabel(Cycle c, {DateTime? now}) {
  final n = now ?? DateTime.now();
  if (c.endAt == null) return 'Since ${_short(c.startAt, n)}';
  final lastDay = c.endAt!.subtract(const Duration(seconds: 1));
  if (sameDay(lastDay, c.startAt)) return _short(c.startAt, n);
  return '${_short(c.startAt, n)} – ${_short(lastDay, n)}';
}

/// Calendar days counted inclusively; UTC avoids daylight-saving surprises.
int _days(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays + 1;

/// Which day of a running cycle [now] falls on: 1 on the day it started.
int cycleDayNumber(Cycle c, {DateTime? now}) => _days(c.startAt, now ?? DateTime.now());

/// "Day 9 · started 9:00 AM" or "30 days".
String cycleDetail(Cycle c, {DateTime? now}) {
  final n = now ?? DateTime.now();
  if (c.endAt == null) return 'Day ${_days(c.startAt, n)} · started ${fmtDate(c.startAt)}, ${fmtTime(c.startAt)}';
  final d = _days(c.startAt, c.endAt!.subtract(const Duration(seconds: 1)));
  return '$d day${d == 1 ? '' : 's'}';
}
