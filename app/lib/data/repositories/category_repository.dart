import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// Thrown when a category change can't be made; the message is for people.
class CategoryException implements Exception {
  CategoryException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Screens never talk to the database directly; they go through a repository.
/// If sync is added later, only this layer changes.
class CategoryRepository {
  CategoryRepository(this._db);
  final AppDatabase _db;

  /// A live stream: it emits again whenever the categories table changes, so
  /// the UI updates itself with no manual refresh. Archived categories are
  /// left out unless [includeArchived] (for the Categories page).
  Stream<List<Category>> watchAll({CategoryKind? kind, bool includeArchived = false}) {
    final q = _db.select(_db.categories)
      ..where((c) => c.deletedAt.isNull())
      ..orderBy([(c) => OrderingTerm(expression: c.archived), (c) => OrderingTerm(expression: c.sortOrder)]);
    if (!includeArchived) q.where((c) => c.archived.equals(false));
    if (kind != null) q.where((c) => c.kind.equalsValue(kind));
    return q.watch();
  }

  Future<void> _checkName(String name, CategoryKind kind, {String? exceptId}) async {
    final n = name.trim();
    if (n.isEmpty) throw CategoryException('Give the category a name.');
    if (n.length > 60) throw CategoryException('Keep the name under 60 characters.');
    final same = await (_db.select(_db.categories)
          ..where((c) =>
              c.deletedAt.isNull() & c.kind.equalsValue(kind) & c.name.lower().equals(n.toLowerCase())))
        .get();
    if (same.any((c) => c.id != exceptId)) throw CategoryException('There’s already a category called “$n”.');
  }

  Future<String> create({
    required String name,
    required CategoryKind kind,
    required String iconKey,
    required int colorValue,
  }) async {
    await _checkName(name, kind);
    final count = await _db.categories.count().getSingle();
    final row = await _db.into(_db.categories).insertReturning(CategoriesCompanion.insert(
          name: name.trim(),
          kind: kind,
          iconKey: iconKey,
          colorValue: colorValue,
          sortOrder: Value(count),
        ));
    return row.id;
  }

  /// Renaming keeps every entry: entries point at the category's id.
  Future<void> update(Category c, {String? name, String? iconKey, int? colorValue}) async {
    if (name != null) await _checkName(name, c.kind, exceptId: c.id);
    await (_db.update(_db.categories)..where((x) => x.id.equals(c.id))).write(CategoriesCompanion(
          name: name == null ? const Value.absent() : Value(name.trim()),
          iconKey: Value.absentIfNull(iconKey),
          colorValue: Value.absentIfNull(colorValue),
          updatedAt: Value(DateTime.now()),
        ));
  }

  /// Archived categories disappear from pickers and budgets, but entries
  /// that use them keep their category, so history doesn't change.
  Future<void> setArchived(String id, bool archived) =>
      (_db.update(_db.categories)..where((c) => c.id.equals(id)))
          .write(CategoriesCompanion(archived: Value(archived), updatedAt: Value(DateTime.now())));
}
