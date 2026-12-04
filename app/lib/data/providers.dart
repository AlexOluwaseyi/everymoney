import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/cycles.dart';
import 'db/app_database.dart';
import 'models.dart';
import 'repositories/account_repository.dart';
import 'repositories/category_repository.dart';
import 'repositories/cycle_repository.dart';
import 'repositories/entry_repository.dart';
import 'repositories/prefs_repository.dart';

/// Riverpod "providers" are app-wide singletons that widgets can read with
/// `ref.watch(...)`. Tests override [databaseProvider] with an in-memory DB.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.defaults();
  ref.onDispose(db.close);
  return db;
});

final categoryRepositoryProvider = Provider((ref) => CategoryRepository(ref.watch(databaseProvider)));
final accountRepositoryProvider = Provider((ref) => AccountRepository(ref.watch(databaseProvider)));
final entryRepositoryProvider = Provider((ref) => EntryRepository(ref.watch(databaseProvider)));
final prefsRepositoryProvider = Provider((ref) => PrefsRepository(ref.watch(databaseProvider)));
final cycleRepositoryProvider = Provider((ref) => CycleRepository(ref.watch(databaseProvider)));

/// A StreamProvider turns a Stream into an `AsyncValue` (loading / data /
/// error) that widgets can render with `.when(...)`.
final categoriesProvider = StreamProvider.family<List<Category>, CategoryKind?>(
  (ref, kind) => ref.watch(categoryRepositoryProvider).watchAll(kind: kind),
);

final accountsProvider = StreamProvider<List<AccountWithBalance>>(
  (ref) => ref.watch(accountRepositoryProvider).watchWithBalances(),
);

/// A "family" provider takes an argument. The argument must compare equal
/// when it means the same thing, so Riverpod can reuse the stream; Dart
/// records like `(from: …, to: …)` do that automatically.
typedef EntryQuery = ({DateTime? from, DateTime? to, String? accountId});

final entriesProvider = StreamProvider.family<List<EntryView>, EntryQuery>(
  (ref, q) => ref.watch(entryRepositoryProvider).watch(from: q.from, to: q.to, accountId: q.accountId),
);

final periodEntriesProvider = StreamProvider.family<List<EntryView>, Period>(
  (ref, p) => ref.watch(entryRepositoryProvider).watchPeriod(p),
);

/// Every cycle, oldest first.
final cyclesProvider = StreamProvider<List<Cycle>>((ref) => ref.watch(cycleRepositoryProvider).watchAll());

final earliestEntryProvider = StreamProvider<DateTime?>((ref) => ref.watch(entryRepositoryProvider).watchEarliest());
