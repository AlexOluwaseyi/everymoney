import 'package:drift/drift.dart';

import '../../core/cycles.dart';
import '../../core/dates.dart';
import '../db/app_database.dart';
import '../ledger.dart';

/// Thrown when a change would alter a cycle whose books have been balanced.
/// The UI offers to unlock the cycle and try again.
class CycleLockedException implements Exception {
  CycleLockedException(this.cycle);
  final Cycle cycle;
  String get message => 'The books for ${cycleLabel(cycle)} are balanced and locked.';
  @override
  String toString() => message;
}

/// Thrown when a change (like an account's starting balance) would alter
/// every balanced cycle's numbers. The UI offers to unlock them all.
class BooksLockedException implements Exception {
  BooksLockedException(this.cycles);
  final List<Cycle> cycles;
  @override
  String toString() => '${cycles.length} balanced cycle(s) would change';
}

class BooksResult {
  const BooksResult({required this.adjustments, required this.locked});
  final int adjustments;
  final bool locked;
}

class BooksRepository {
  BooksRepository(this._db);
  final AppDatabase _db;

  /// Loads everything needed to work out balances, fresh from the database.
  Future<PeriodLedger> ledgerUntil(DateTime end) async {
    final accounts = await (_db.select(_db.accounts)..where((a) => a.deletedAt.isNull())).get();
    final entries = await (_db.select(_db.entries)..where((e) => e.deletedAt.isNull())).get();
    return computeLedger(accounts: accounts, entries: entries, end: end);
  }

  /// The moment a balance check applies to: the end of a closed cycle, or now.
  static DateTime checkTime(Cycle? cycle, {DateTime? now}) => cycle?.endAt ?? (now ?? DateTime.now());

  /// Compares [actual] balances (account id → kobo) with the records at the
  /// check time, adds one adjustment per difference, and locks [cycle] if it
  /// has ended. Accounts missing from [actual] are taken as matching.
  Future<BooksResult> balanceBooks({Cycle? cycle, required Map<String, int> actual}) =>
      _db.transaction(() async {
        final at = checkTime(cycle);
        final expected = {for (final l in (await ledgerUntil(at)).accounts) l.account.id: l.cf};
        // Adjustments go just inside the cycle, so they count in it.
        final when = cycle?.endAt != null ? at.subtract(const Duration(seconds: 1)) : at;

        var n = 0;
        for (final MapEntry(key: id, value: real) in actual.entries) {
          final diff = real - (expected[id] ?? 0);
          if (diff == 0) continue;
          await _db.into(_db.entries).insert(EntriesCompanion.insert(
                kind: diff > 0 ? EntryKind.adjustmentIn : EntryKind.adjustmentOut,
                amount: diff.abs(),
                accountId: id,
                occurredAt: when,
                note: Value(diff > 0
                    ? 'Balance check ${fmtDate(at)}: more than recorded'
                    : 'Balance check ${fmtDate(at)}: unrecorded spending'),
              ));
          n++;
        }
        final lock = cycle != null && cycle.endAt != null;
        if (lock) {
          await (_db.update(_db.cycles)..where((c) => c.id.equals(cycle.id))).write(
              CyclesCompanion(reconciledAt: Value(DateTime.now()), updatedAt: Value(DateTime.now())));
        }
        return BooksResult(adjustments: n, locked: lock);
      });

  /// Every cycle whose books are balanced.
  static Future<List<Cycle>> lockedCycles(AppDatabase db) =>
      (db.select(db.cycles)..where((c) => c.deletedAt.isNull() & c.reconciledAt.isNotNull())).get();

  Future<void> unlockAll(Iterable<String> ids) async {
    for (final id in ids) {
      await unlock(id);
    }
  }

  Future<void> unlock(String cycleId) => (_db.update(_db.cycles)..where((c) => c.id.equals(cycleId)))
      .write(CyclesCompanion(reconciledAt: const Value(null), updatedAt: Value(DateTime.now())));

  /// The balanced (locked) cycle that contains moment [t], if any.
  static Future<Cycle?> lockedAt(AppDatabase db, DateTime t) async {
    final locked = await (db.select(db.cycles)
          ..where((c) => c.deletedAt.isNull() & c.reconciledAt.isNotNull()))
        .get();
    for (final c in locked) {
      if (!t.isBefore(c.startAt) && (c.endAt == null || t.isBefore(c.endAt!))) return c;
    }
    return null;
  }
}
