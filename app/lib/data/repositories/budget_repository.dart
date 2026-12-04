import 'package:drift/drift.dart';

import '../db/app_database.dart';

class BudgetRepository {
  BudgetRepository(this._db);
  final AppDatabase _db;

  SimpleSelectStatement<$BudgetsTable, Budget> _live(String periodKey) =>
      _db.select(_db.budgets)..where((b) => b.periodKey.equals(periodKey) & b.deletedAt.isNull());

  Stream<List<Budget>> watchFor(String periodKey) => _live(periodKey).watch();

  /// Sets a category's limit for a period, replacing any earlier one.
  Future<void> setLimit({required String categoryId, required String periodKey, required int limit}) =>
      _db.transaction(() async {
        if (limit < 0) throw ArgumentError('A limit can’t be negative');
        final existing = await (_live(periodKey)..where((b) => b.categoryId.equals(categoryId))).getSingleOrNull();
        if (existing == null) {
          await _db.into(_db.budgets).insert(
              BudgetsCompanion.insert(categoryId: categoryId, periodKey: periodKey, limitAmount: limit));
        } else {
          await (_db.update(_db.budgets)..where((b) => b.id.equals(existing.id)))
              .write(BudgetsCompanion(limitAmount: Value(limit), updatedAt: Value(DateTime.now())));
        }
      });

  Future<void> remove(String budgetId) => (_db.update(_db.budgets)..where((b) => b.id.equals(budgetId)))
      .write(BudgetsCompanion(deletedAt: Value(DateTime.now()), updatedAt: Value(DateTime.now())));

  /// Copies every limit from one period to another, skipping categories that
  /// already have a limit there. Returns how many were copied.
  Future<int> copy({required String from, required String to}) => _db.transaction(() async {
        final source = await _live(from).get();
        final already = {for (final b in await _live(to).get()) b.categoryId};
        var n = 0;
        for (final b in source) {
          if (already.contains(b.categoryId)) continue;
          await _db.into(_db.budgets).insert(
              BudgetsCompanion.insert(categoryId: b.categoryId, periodKey: to, limitAmount: b.limitAmount));
          n++;
        }
        return n;
      });
}
