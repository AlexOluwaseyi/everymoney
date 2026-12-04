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

/// Cycles form one unbroken timeline: each cycle ends at the exact moment
/// the next one starts, and only the newest one is open (no end yet).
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

  /// Starts a new cycle at [at], closing the current one at the same moment.
  /// [at] can be in the past (salary landed yesterday) but must be after the
  /// current cycle began. Returns the new cycle's id.
  Future<String> startNew(DateTime when) => _db.transaction(() async {
        final at = _toSecond(when);
        final all = await _all();
        final now = DateTime.now();
        if (at.isAfter(now.add(const Duration(minutes: 1)))) {
          throw CycleException('A cycle can’t start in the future.');
        }
        if (all.isNotEmpty) {
          final open = all.last;
          if (!at.isAfter(open.startAt)) {
            throw CycleException(
                'The current cycle started ${fmtDate(open.startAt)} at ${fmtTime(open.startAt)}. '
                'Pick a later time, or change that cycle’s start in Cycles.');
          }
          await _write(open.id, CyclesCompanion(endAt: Value(at)));
        }
        return (await _db.into(_db.cycles).insertReturning(CyclesCompanion.insert(startAt: at))).id;
      });

  /// Removes a cycle by merging it into the one before: the earlier cycle now
  /// runs until this one would have ended. Removing the newest cycle reopens
  /// the previous one, which is how "Undo" works.
  Future<void> remove(String id) => _db.transaction(() async {
        final all = await _all();
        final i = all.indexWhere((c) => c.id == id);
        if (i < 0) return;
        _refuseIfLocked([all[i], if (i > 0) all[i - 1]]);
        if (i > 0) await _write(all[i - 1].id, CyclesCompanion(endAt: Value(all[i].endAt)));
        await _write(id, CyclesCompanion(deletedAt: Value(DateTime.now())));
        // Entries pinned to this cycle go back to counting by their date.
        await (_db.update(_db.entries)..where((e) => e.cycleId.equals(id)))
            .write(const EntriesCompanion(cycleId: Value(null)));
      });

  /// Moves when a cycle began. The previous cycle's end moves with it, so
  /// there is never a gap or an overlap.
  Future<void> moveStart(String id, DateTime when) => _db.transaction(() async {
        final newStart = _toSecond(when);
        final all = await _all();
        final i = all.indexWhere((c) => c.id == id);
        if (i < 0) return;
        final c = all[i];
        _refuseIfLocked([c, if (i > 0) all[i - 1]]);
        if (i > 0 && !newStart.isAfter(all[i - 1].startAt)) {
          throw CycleException('That is before the previous cycle began (${fmtDate(all[i - 1].startAt)}).');
        }
        if (c.endAt != null && !newStart.isBefore(c.endAt!)) {
          throw CycleException('That is after this cycle ended (${fmtDate(c.endAt!)}).');
        }
        if (newStart.isAfter(DateTime.now().add(const Duration(minutes: 1)))) {
          throw CycleException('A cycle can’t start in the future.');
        }
        await _write(id, CyclesCompanion(startAt: Value(newStart)));
        if (i > 0) await _write(all[i - 1].id, CyclesCompanion(endAt: Value(newStart)));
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
