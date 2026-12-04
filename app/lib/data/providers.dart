import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'db/app_database.dart';
import 'repositories/category_repository.dart';

/// Riverpod "providers" are app-wide singletons that widgets can read with
/// `ref.watch(...)`. Tests override [databaseProvider] with an in-memory DB.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.defaults();
  ref.onDispose(db.close);
  return db;
});

final categoryRepositoryProvider = Provider(
  (ref) => CategoryRepository(ref.watch(databaseProvider)),
);

/// A StreamProvider turns a Stream into an `AsyncValue` (loading / data /
/// error) that widgets can render with `.when(...)`.
final categoriesProvider = StreamProvider.family<List<Category>, CategoryKind?>(
  (ref, kind) => ref.watch(categoryRepositoryProvider).watchAll(kind: kind),
);
