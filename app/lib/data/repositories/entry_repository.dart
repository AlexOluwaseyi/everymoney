import 'package:drift/drift.dart';

import '../../core/cycles.dart';
import '../db/app_database.dart';
import '../models.dart';
import 'books_repository.dart';

class EntryRepository {
  EntryRepository(this._db);
  final AppDatabase _db;

  /// The entries that count in a period (see [Period] for the rules), for
  /// Records, Analysis, Budgets and the plan. Left out:
  /// - top-ups and withdrawals made outside the app (they're on the
  ///   investment's own page; one to or from an account here is a transfer);
  /// - anything touching only accounts that don't count in the total.
  Stream<List<EntryView>> watchPeriod(Period p) =>
      watch(from: p.start, to: p.end, cycleId: p.cycleId, unpinnedOnly: true).map((list) => [
            for (final v in list)
              if (countsInRecords(v)) v,
          ]);

  static bool countsInRecords(EntryView v) {
    if (v.entry.kind == EntryKind.topUp || v.entry.kind == EntryKind.withdrawal) return false;
    return v.account.countInTotal || (v.toAccount?.countInTotal ?? false);
  }

  /// Entries in `[from, to)`, optionally only those touching one account,
  /// newest first, joined with their accounts and category.
  ///
  /// With [cycleId], entries pinned to that cycle are included wherever their
  /// date is. With [unpinnedOnly], entries pinned to some cycle are left out
  /// of plain date ranges, because they belong to that cycle instead.
  Stream<List<EntryView>> watch({
    DateTime? from,
    DateTime? to,
    String? accountId,
    String? cycleId,
    bool unpinnedOnly = false,
  }) {
    final e = _db.entries;
    // The accounts table is joined twice (from and to), so the second copy
    // needs its own name in SQL: an alias.
    final toAcc = _db.alias(_db.accounts, 'to_acc');

    final q = _db.select(e).join([
      innerJoin(_db.accounts, _db.accounts.id.equalsExp(e.accountId)),
      leftOuterJoin(toAcc, toAcc.id.equalsExp(e.toAccountId)),
      leftOuterJoin(_db.categories, _db.categories.id.equalsExp(e.categoryId)),
    ]);

    Expression<bool> inRange = const Constant(true);
    if (from != null) inRange &= e.occurredAt.isBiggerOrEqualValue(from);
    if (to != null) inRange &= e.occurredAt.isSmallerThanValue(to);
    if (unpinnedOnly) inRange = e.cycleId.isNull() & inRange;
    if (cycleId != null) inRange = e.cycleId.equals(cycleId) | inRange;

    Expression<bool> where = e.deletedAt.isNull() & inRange;
    if (accountId != null) where &= e.accountId.equals(accountId) | e.toAccountId.equals(accountId);
    q
      ..where(where)
      ..orderBy([OrderingTerm.desc(e.occurredAt), OrderingTerm.desc(e.createdAt)]);

    return q.watch().map((rows) => [
          for (final r in rows)
            EntryView(
              entry: r.readTable(e),
              account: r.readTable(_db.accounts),
              toAccount: r.readTableOrNull(toAcc),
              category: r.readTableOrNull(_db.categories),
            ),
        ]);
  }

  Future<Entry?> getById(String id) =>
      (_db.select(_db.entries)..where((x) => x.id.equals(id) & x.deletedAt.isNull())).getSingleOrNull();

  /// Refuses changes at a time inside a balanced cycle.
  Future<void> _checkUnlocked(DateTime t) async {
    final c = await BooksRepository.lockedAt(_db, t);
    if (c != null) throw CycleLockedException(c);
  }

  /// Inserts a new entry, or updates one when [EntryDraft.id] is set.
  /// The rules here are the last line of defence; the editor checks them too.
  /// Throws [CycleLockedException] if the old or new time is in a balanced cycle.
  Future<String> save(EntryDraft d) async {
    if (d.amount <= 0) throw ArgumentError('Amount must be above zero');
    final isTransfer = d.kind == EntryKind.transfer;
    if (isTransfer && (d.toAccountId == null || d.toAccountId == d.accountId)) {
      throw ArgumentError('A transfer needs two different accounts');
    }
    final needsCategory = d.kind == EntryKind.income || d.kind == EntryKind.expense;
    if (needsCategory && d.categoryId == null) throw ArgumentError('Pick a category');
    await _checkUnlocked(d.occurredAt);
    if (d.id != null) {
      final old = await getById(d.id!);
      if (old != null) await _checkUnlocked(old.occurredAt);
    }

    final row = EntriesCompanion(
      kind: Value(d.kind),
      amount: Value(d.amount),
      accountId: Value(d.accountId),
      toAccountId: Value(isTransfer ? d.toAccountId : null),
      categoryId: Value(needsCategory ? d.categoryId : null),
      occurredAt: Value(d.occurredAt),
      note: Value(d.note.trim()),
      cycleId: Value(d.cycleId),
      updatedAt: Value(DateTime.now()),
    );
    if (d.id == null) {
      return (await _db.into(_db.entries).insertReturning(row)).id;
    }
    await (_db.update(_db.entries)..where((x) => x.id.equals(d.id!))).write(row);
    return d.id!;
  }

  /// When the oldest entry happened, to know if anything predates the first cycle.
  Stream<DateTime?> watchEarliest() {
    final e = _db.entries;
    final earliest = e.occurredAt.min();
    final q = _db.selectOnly(e)
      ..addColumns([earliest])
      ..where(e.deletedAt.isNull());
    return q.map((r) => r.read(earliest)).watchSingle();
  }

  Future<void> delete(String id) => _setDeleted(id, DateTime.now());
  Future<void> restore(String id) => _setDeleted(id, null);

  Future<void> _setDeleted(String id, DateTime? at) async {
    final e = await (_db.select(_db.entries)..where((x) => x.id.equals(id))).getSingleOrNull();
    if (e != null) await _checkUnlocked(e.occurredAt);
    await (_db.update(_db.entries)..where((x) => x.id.equals(id)))
        .write(EntriesCompanion(deletedAt: Value(at), updatedAt: Value(DateTime.now())));
  }

  /// Every live entry, without joins: what the ledger needs.
  Stream<List<Entry>> watchAllRaw() => (_db.select(_db.entries)..where((e) => e.deletedAt.isNull())).watch();
}
