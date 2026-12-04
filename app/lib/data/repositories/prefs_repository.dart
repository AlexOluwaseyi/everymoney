import '../db/app_database.dart';

class PrefsRepository {
  PrefsRepository(this._db);
  final AppDatabase _db;

  Future<String?> get(String key) async =>
      (await (_db.select(_db.prefs)..where((p) => p.key.equals(key))).getSingleOrNull())?.value;

  Future<void> set(String key, String value) =>
      _db.into(_db.prefs).insertOnConflictUpdate(PrefsCompanion.insert(key: key, value: value));
}
