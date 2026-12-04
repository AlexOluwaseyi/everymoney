import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../models.dart';
import 'books_repository.dart';

class AccountRepository {
  AccountRepository(this._db);
  final AppDatabase _db;

  /// Every account with its balance, kept live.
  ///
  /// Balance = opening balance + every entry from `opening_at` onward.
  /// Entries before `opening_at` are already inside the opening balance, so
  /// importing old history later never double-counts.
  ///
  /// This is written in SQL because the database can add up thousands of
  /// rows far faster than loading them into Dart. `readsFrom` tells drift
  /// which tables to watch, so the stream re-runs when an entry changes.
  Stream<List<AccountWithBalance>> watchWithBalances() {
    return _db.customSelect(
      '''
      SELECT a.*,
        a.opening_balance + COALESCE((
          SELECT SUM(CASE
            WHEN e.kind IN ('income', 'adjustmentIn', 'gain', 'topUp') AND e.account_id = a.id THEN  e.amount
            WHEN e.kind IN ('expense', 'adjustmentOut', 'loss', 'withdrawal') AND e.account_id = a.id THEN -e.amount
            WHEN e.kind = 'transfer' AND e.account_id    = a.id THEN -e.amount
            WHEN e.kind = 'transfer' AND e.to_account_id = a.id THEN  e.amount
            ELSE 0 END)
          FROM entries e
          WHERE e.deleted_at IS NULL
            AND (e.account_id = a.id OR e.to_account_id = a.id)
            AND e.occurred_at >= a.opening_at
        ), 0) AS balance
      FROM accounts a
      WHERE a.deleted_at IS NULL
      ORDER BY a.archived, a.sort_order, a.created_at
      ''',
      readsFrom: {_db.accounts, _db.entries},
    ).watch().map((rows) => [
          for (final r in rows)
            AccountWithBalance(_db.accounts.map(r.data), r.read<int>('balance')),
        ]);
  }

  Future<Account?> getById(String id) =>
      (_db.select(_db.accounts)..where((a) => a.id.equals(id))).getSingleOrNull();

  Future<Account> create({
    required String name,
    required AccountKind kind,
    String? institution,
    required int openingBalance,
    required DateTime openingAt,
    required int colorValue,
    int? goalTarget,
    DateTime? goalDueAt,
    String? investmentType,
    bool countInTotal = true,
  }) async {
    final count = await _db.accounts.count().getSingle();
    return _db.into(_db.accounts).insertReturning(AccountsCompanion.insert(
          name: name,
          kind: kind,
          institution: Value(institution),
          openingBalance: Value(openingBalance),
          openingAt: openingAt,
          colorValue: colorValue,
          sortOrder: Value(count),
          goalTarget: Value(goalTarget),
          goalDueAt: Value(goalDueAt),
          investmentType: Value(investmentType),
          countInTotal: Value(countInTotal),
        ));
  }

  Future<void> update(String id, AccountsCompanion changes) async {
    // An account's starting balance and "as of" time feed into its balance
    // at every moment, so changing either would rewrite balanced books.
    final touchesBalance = changes.openingBalance.present || changes.openingAt.present || changes.deletedAt.present;
    if (touchesBalance) {
      final old = await getById(id);
      final changed = old != null &&
          ((changes.openingBalance.present && changes.openingBalance.value != old.openingBalance) ||
              (changes.openingAt.present && changes.openingAt.value != old.openingAt) ||
              (changes.deletedAt.present && old.openingBalance != 0));
      if (changed) {
        final locked = await BooksRepository.lockedCycles(_db);
        if (locked.isNotEmpty) throw BooksLockedException(locked);
      }
    }
    await (_db.update(_db.accounts)..where((a) => a.id.equals(id)))
        .write(changes.copyWith(updatedAt: Value(DateTime.now())));
  }

  Future<void> setArchived(String id, bool archived) =>
      update(id, AccountsCompanion(archived: Value(archived)));

  /// Accounts with entries can only be archived, otherwise those entries
  /// would point at nothing and past balances would change.
  Future<bool> hasEntries(String id) async {
    final e = _db.entries;
    final q = _db.selectOnly(e)
      ..addColumns([e.id.count()])
      ..where(e.deletedAt.isNull() & (e.accountId.equals(id) | e.toAccountId.equals(id)));
    return (await q.map((r) => r.read(e.id.count())!).getSingle()) > 0;
  }

  /// Deletes an account *and every record touching it*, as if it had never
  /// been added: for one added by mistake. Transfers to or from it go too,
  /// so the other accounts' balances change back. Returns the deletion time,
  /// which [restoreWithRecords] needs to undo exactly this.
  ///
  /// Throws [BooksLockedException] if that would change balanced books.
  Future<DateTime> deleteWithRecords(String id) => _db.transaction(() async {
    final e = _db.entries;
    final touching = e.deletedAt.isNull() & (e.accountId.equals(id) | e.toAccountId.equals(id));
    final records = await (_db.select(e)..where((_) => touching)).get();
    final account = await getById(id);
    final locked = await BooksRepository.lockedCycles(_db);
    final affected = account != null && account.openingBalance != 0
        ? locked
        : [
            for (final c in locked)
              if (records.any(
                (r) => !r.occurredAt.isBefore(c.startAt) && (c.endAt == null || r.occurredAt.isBefore(c.endAt!)),
              ))
                c,
          ];
    if (affected.isNotEmpty) throw BooksLockedException(affected);

    final now = DateTime.now();
    await (_db.update(e)..where((_) => touching)).write(EntriesCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    await (_db.update(
      _db.accounts,
    )..where((a) => a.id.equals(id))).write(AccountsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    return now;
  });

  /// Undoes [deleteWithRecords]: brings back the account and the records
  /// deleted with it (and only those).
  Future<void> restoreWithRecords(String id, DateTime deletedAt) => _db.transaction(() async {
    final e = _db.entries;
    final now = DateTime.now();
    await (_db.update(e)
          ..where((x) => x.deletedAt.equals(deletedAt) & (x.accountId.equals(id) | x.toAccountId.equals(id))))
        .write(EntriesCompanion(deletedAt: const Value(null), updatedAt: Value(now)));
    await (_db.update(
      _db.accounts,
    )..where((a) => a.id.equals(id))).write(AccountsCompanion(deletedAt: const Value(null), updatedAt: Value(now)));
  });

  /// Saves the order accounts are listed in: [ids] first to last.
  Future<void> reorder(List<String> ids) => _db.transaction(() async {
        for (final (i, id) in ids.indexed) {
          await (_db.update(_db.accounts)..where((a) => a.id.equals(id)))
              .write(AccountsCompanion(sortOrder: Value(i), updatedAt: Value(DateTime.now())));
        }
      });

  /// Soft delete: the row stays, marked deleted, so it can sync later.
  Future<void> delete(String id) => update(id, AccountsCompanion(deletedAt: Value(DateTime.now())));
  Future<void> restore(String id) => update(id, const AccountsCompanion(deletedAt: Value(null)));
}
