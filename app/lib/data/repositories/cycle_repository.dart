import 'package:drift/drift.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../db/app_database.dart';

/// Thrown when a cycle change would break the timeline. The message is
/// written to be shown to the person as-is.
class CycleException implements Exception {
  CycleException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Cycles never overlap. Starting a cycle while one is running ends that one
/// at the same moment, so the two touch ("back to back"). A cycle can also be
/// ended on its own, which leaves a gap until the next one starts; time in a
/// gap belongs to no cycle. Only the newest cycle can be open (no end yet).
/// Every method here keeps that true, inside a transaction so a half-done
/// change can never be saved.
class CycleRepository {
  CycleRepository(this._db);
  final AppDatabase _db;

  /// The database keeps times to the second. Rounding first means two quick
  /// starts in the same second are caught as "not later", instead of making
  /// a cycle that lasts zero seconds.
  static DateTime _toSecond(DateTime t) =>
      DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch ~/ 1000 * 1000);

  SimpleSelectStatement<$CyclesTable, Cycle> _live() =>
      _db.select(_db.cycles)..where((c) => c.deletedAt.isNull());

  /// Oldest first.
  Stream<List<Cycle>> watchAll() =>
      (_live()..orderBy([(c) => OrderingTerm(expression: c.startAt)])).watch();

  Future<List<Cycle>> _all() => (_live()..orderBy([(c) => OrderingTerm(expression: c.startAt)])).get();

  /// True when [a] ends at the exact moment [b] starts, with no gap.
  static bool _backToBack(Cycle a, Cycle b) => a.endAt != null && a.endAt!.isAtSameMomentAs(b.startAt);

  static void _refuseFuture(DateTime at, String what) {
    if (at.isAfter(DateTime.now().add(const Duration(minutes: 1)))) {
      throw CycleException('A cycle can’t $what in the future.');
    }
  }

  /// Starts a new cycle at [at]. A running cycle ends at the same moment.
  /// [at] can be in the past (salary landed yesterday) but must be after the
  /// current cycle began, or after the last one ended. Returns the new id.
  Future<String> startNew(DateTime when) => _db.transaction(() async {
        final at = _toSecond(when);
        final all = await _all();
        _refuseFuture(at, 'start');
        final last = all.lastOrNull;
        if (last != null && last.endAt == null) {
          if (!at.isAfter(last.startAt)) {
            throw CycleException(
                'The current cycle started ${fmtDate(last.startAt)} at ${fmtTime(last.startAt)}. '
                'Pick a later time, or change that cycle’s start in Cycles.');
          }
          await _write(last.id, CyclesCompanion(endAt: Value(at)));
        } else if (last != null && at.isBefore(last.endAt!)) {
          throw CycleException(
              'The last cycle ended ${fmtDate(last.endAt!)} at ${fmtTime(last.endAt!)}. Pick that time or later.');
        }
        return (await _db.into(_db.cycles).insertReturning(CyclesCompanion.insert(startAt: at))).id;
      });

  /// Ends the running cycle at [when] without starting another. Until the
  /// next cycle starts, entries belong to no cycle.
  Future<void> endCurrent(DateTime when) => _db.transaction(() async {
        final at = _toSecond(when);
        final open = (await _all()).lastOrNull;
        if (open == null || open.endAt != null) throw CycleException('No cycle is running.');
        _refuseFuture(at, 'end');
        if (!at.isAfter(open.startAt)) {
          throw CycleException('This cycle started ${fmtDate(open.startAt)} at ${fmtTime(open.startAt)}. Pick a later time.');
        }
        await _write(open.id, CyclesCompanion(endAt: Value(at)));
      });

  /// Undoes [endCurrent]: the newest cycle runs again.
  Future<void> reopen(String id) => _db.transaction(() async {
        final last = (await _all()).lastOrNull;
        if (last == null || last.id != id || last.endAt == null) return;
        _refuseIfLocked([last]);
        await _write(id, const CyclesCompanion(endAt: Value(null)));
      });

  /// Removes a cycle. If the cycle before ran right up to it, that one now
  /// runs until this one would have ended (so removing the newest cycle
  /// reopens the previous one, which is how "Undo" works). Otherwise its time
  /// simply becomes part of the gap between cycles.
  Future<void> remove(String id) => _db.transaction(() async {
        final all = await _all();
        final i = all.indexWhere((c) => c.id == id);
        if (i < 0) return;
        final merge = i > 0 && _backToBack(all[i - 1], all[i]);
        _refuseIfLocked([all[i], if (merge) all[i - 1]]);
        if (merge) await _write(all[i - 1].id, CyclesCompanion(endAt: Value(all[i].endAt)));
        await _write(id, CyclesCompanion(deletedAt: Value(DateTime.now())));
        // Entries pinned to this cycle go back to counting by their date.
        await (_db.update(_db.entries)..where((e) => e.cycleId.equals(id)))
            .write(const EntriesCompanion(cycleId: Value(null)));
      });

  /// Moves when a cycle began. If the previous cycle ran right up to it, that
  /// one's end moves too, so no gap opens; otherwise the start can move
  /// anywhere in the gap, but not into the previous cycle.
  Future<void> moveStart(String id, DateTime when) => _db.transaction(() async {
        final newStart = _toSecond(when);
        final all = await _all();
        final i = all.indexWhere((c) => c.id == id);
        if (i < 0) return;
        final c = all[i];
        final drag = i > 0 && _backToBack(all[i - 1], c);
        _refuseIfLocked([c, if (drag) all[i - 1]]);
        if (drag && !newStart.isAfter(all[i - 1].startAt)) {
          throw CycleException('That is before the previous cycle began (${fmtDate(all[i - 1].startAt)}).');
        }
        if (i > 0 && !drag && newStart.isBefore(all[i - 1].endAt!)) {
          throw CycleException('That is before the previous cycle ended (${fmtDate(all[i - 1].endAt!)}).');
        }
        if (c.endAt != null && !newStart.isBefore(c.endAt!)) {
          throw CycleException('That is after this cycle ended (${fmtDate(c.endAt!)}).');
        }
        _refuseFuture(newStart, 'start');
        await _write(id, CyclesCompanion(startAt: Value(newStart)));
        if (drag) await _write(all[i - 1].id, CyclesCompanion(endAt: Value(newStart)));
      });

  /// Moves when an ended cycle ended. If the next cycle starts right at that
  /// moment, its start moves too (see [moveStart]); otherwise the end can
  /// move anywhere up to the next cycle's start.
  Future<void> moveEnd(String id, DateTime when) => _db.transaction(() async {
        final newEnd = _toSecond(when);
        final all = await _all();
        final i = all.indexWhere((c) => c.id == id);
        if (i < 0 || all[i].endAt == null) return;
        final c = all[i];
        final next = i + 1 < all.length ? all[i + 1] : null;
        if (next != null && _backToBack(c, next)) return moveStart(next.id, newEnd);
        _refuseIfLocked([c]);
        _refuseFuture(newEnd, 'end');
        if (!newEnd.isAfter(c.startAt)) {
          throw CycleException('That is before this cycle started (${fmtDate(c.startAt)}).');
        }
        if (next != null && newEnd.isAfter(next.startAt)) {
          throw CycleException('That is after the next cycle started (${fmtDate(next.startAt)}).');
        }
        await _write(id, CyclesCompanion(endAt: Value(newEnd)));
      });

  /// Balanced cycles can't have their start or end moved.
  void _refuseIfLocked(List<Cycle> affected) {
    for (final c in affected) {
      if (c.reconciledAt != null) {
        throw CycleException('The books for ${cycleLabel(c)} are balanced. Unlock them first (Cycles → ⋮ → Unlock books).');
      }
    }
  }

  Future<void> _write(String id, CyclesCompanion changes) =>
      (_db.update(_db.cycles)..where((c) => c.id.equals(id)))
          .write(changes.copyWith(updatedAt: Value(DateTime.now())));
}
