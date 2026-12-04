import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/cycles.dart';
import 'db/app_database.dart';
import 'models.dart';
import 'investments.dart';
import 'ledger.dart';
import 'repositories/account_repository.dart';
import 'repositories/books_repository.dart';
import 'repositories/budget_repository.dart';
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
final prefsProvider = StreamProvider<Map<String, String>>((ref) => ref.watch(prefsRepositoryProvider).watchAll());
final cycleRepositoryProvider = Provider((ref) => CycleRepository(ref.watch(databaseProvider)));
final booksRepositoryProvider = Provider((ref) => BooksRepository(ref.watch(databaseProvider)));
final investmentRepositoryProvider = Provider((ref) => InvestmentRepository(ref.watch(databaseProvider)));
final budgetRepositoryProvider = Provider((ref) => BudgetRepository(ref.watch(databaseProvider)));

/// Limits for one period, by its budget key (see `budgetKeyOf`).
final budgetsProvider = StreamProvider.family<List<Budget>, String>(
  (ref, key) => ref.watch(budgetRepositoryProvider).watchFor(key),
);

/// A StreamProvider turns a Stream into an `AsyncValue` (loading / data /
/// error) that widgets can render with `.when(...)`.
final categoriesProvider = StreamProvider.family<List<Category>, CategoryKind?>(
  (ref, kind) => ref.watch(categoryRepositoryProvider).watchAll(kind: kind),
);

/// Every category including archived ones, for the Categories page.
final allCategoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchAll(includeArchived: true),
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

final rawEntriesProvider = StreamProvider<List<Entry>>((ref) => ref.watch(entryRepositoryProvider).watchAllRaw());

/// The books for a period, recomputed whenever an entry or account changes.
/// Only accounts that count in the total are in the books.
/// It combines two streams, so it returns an AsyncValue itself: loading until
/// both have data.
final ledgerProvider = Provider.family<AsyncValue<PeriodLedger>, Period>((ref, p) {
  final accounts = ref.watch(accountsProvider);
  final entries = ref.watch(rawEntriesProvider);
  if (accounts.hasError) return AsyncError(accounts.error!, accounts.stackTrace!);
  if (entries.hasError) return AsyncError(entries.error!, entries.stackTrace!);
  final a = accounts.value, e = entries.value;
  if (a == null || e == null) return const AsyncLoading();
  return AsyncData(computeLedger(
      accounts: [for (final x in a) if (x.account.countInTotal) x.account], entries: e, start: p.start, end: p.end));
});

final earliestEntryProvider = StreamProvider<DateTime?>((ref) => ref.watch(entryRepositoryProvider).watchEarliest());
