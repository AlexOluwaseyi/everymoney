import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// Screens never talk to the database directly; they go through a repository.
/// If sync is added later, only this layer changes.
class CategoryRepository {
  CategoryRepository(this._db);
  final AppDatabase _db;

  /// A live stream: it emits again whenever the categories table changes, so
  /// the UI updates itself with no manual refresh.
  Stream<List<Category>> watchAll({CategoryKind? kind}) {
    final q = _db.select(_db.categories)
      ..where((c) => c.deletedAt.isNull() & c.archived.equals(false))
      ..orderBy([(c) => OrderingTerm(expression: c.sortOrder)]);
    if (kind != null) q.where((c) => c.kind.equalsValue(kind));
    return q.watch();
  }
}
