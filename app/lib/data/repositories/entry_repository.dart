import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../models.dart';

class EntryRepository {
  EntryRepository(this._db);
  final AppDatabase _db;

  /// Entries in `[from, to)`, optionally only those touching one account,
  /// newest first, joined with their accounts and category.
  Stream<List<EntryView>> watch({DateTime? from, DateTime? to, String? accountId}) {
    final e = _db.entries;
    // The accounts table is joined twice (from and to), so the second copy
    // needs its own name in SQL: an alias.
    final toAcc = _db.alias(_db.accounts, 'to_acc');

    final q = _db.select(e).join([
      innerJoin(_db.accounts, _db.accounts.id.equalsExp(e.accountId)),
      leftOuterJoin(toAcc, toAcc.id.equalsExp(e.toAccountId)),
      leftOuterJoin(_db.categories, _db.categories.id.equalsExp(e.categoryId)),
    ]);

    Expression<bool> where = e.deletedAt.isNull();
    if (from != null) where &= e.occurredAt.isBiggerOrEqualValue(from);
    if (to != null) where &= e.occurredAt.isSmallerThanValue(to);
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

  /// Inserts a new entry, or updates one when [EntryDraft.id] is set.
  /// The rules here are the last line of defence; the editor checks them too.
  Future<String> save(EntryDraft d) async {
    if (d.amount <= 0) throw ArgumentError('Amount must be above zero');
    final isTransfer = d.kind == EntryKind.transfer;
    if (isTransfer && (d.toAccountId == null || d.toAccountId == d.accountId)) {
      throw ArgumentError('A transfer needs two different accounts');
    }
    if (!isTransfer && d.categoryId == null) throw ArgumentError('Pick a category');

    final row = EntriesCompanion(
      kind: Value(d.kind),
      amount: Value(d.amount),
      accountId: Value(d.accountId),
      toAccountId: Value(isTransfer ? d.toAccountId : null),
      categoryId: Value(isTransfer ? null : d.categoryId),
      occurredAt: Value(d.occurredAt),
      note: Value(d.note.trim()),
      updatedAt: Value(DateTime.now()),
    );
    if (d.id == null) {
      return (await _db.into(_db.entries).insertReturning(row)).id;
    }
    await (_db.update(_db.entries)..where((x) => x.id.equals(d.id!))).write(row);
    return d.id!;
  }

  Future<void> delete(String id) => _setDeleted(id, DateTime.now());
  Future<void> restore(String id) => _setDeleted(id, null);

  Future<void> _setDeleted(String id, DateTime? at) =>
      (_db.update(_db.entries)..where((x) => x.id.equals(id)))
          .write(EntriesCompanion(deletedAt: Value(at), updatedAt: Value(DateTime.now())));
}
