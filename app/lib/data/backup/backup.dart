import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// Thrown when a file isn't a backup this app can read. The message is
/// written to be shown to the person.
class BackupException implements Exception {
  BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// What's in a backup, for the confirmation before restoring.
class BackupSummary {
  const BackupSummary({required this.exportedAt, required this.accounts, required this.entries, required this.cycles});
  final DateTime? exportedAt;
  final int accounts, entries, cycles;
}

/// A full copy of the database as JSON, and the way back.
///
/// Every row is written with drift's generated `toJson()` (dates as
/// milliseconds, enums by name) and read back with `fromJson()`, so the
/// backup format follows the tables automatically. Deleted rows are kept
/// too: they're part of the history a future sync will need.
abstract final class Backup {
  static const format = 'everyday-mo-backup';

  static Future<String> export(AppDatabase db, {DateTime? now}) async {
    List<Map<String, dynamic>> rows(List<DataClass> list) => [for (final r in list) r.toJson()];
    final data = {
      'format': format,
      'schemaVersion': db.schemaVersion,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'tables': {
        'accounts': rows(await db.select(db.accounts).get()),
        'categories': rows(await db.select(db.categories).get()),
        'cycles': rows(await db.select(db.cycles).get()),
        'entries': rows(await db.select(db.entries).get()),
        'budgets': rows(await db.select(db.budgets).get()),
        'prefs': rows(await db.select(db.prefs).get()),
      },
    };
    return const JsonEncoder.withIndent(' ').convert(data);
  }

  static Map<String, dynamic> _parse(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw BackupException('That isn’t a backup file (it isn’t valid JSON).');
    }
    if (json is! Map<String, dynamic> || json['format'] != format) {
      throw BackupException('That isn’t an EveryDay Mo backup from this app.');
    }
    return json;
  }

  static List<Map<String, dynamic>> _table(Map<String, dynamic> json, String name) =>
      [for (final r in (json['tables']?[name] as List? ?? const [])) r as Map<String, dynamic>];

  /// Reads a backup without changing anything, so the person can confirm.
  static BackupSummary summarize(String text) {
    final json = _parse(text);
    bool live(Map<String, dynamic> r) => r['deletedAt'] == null;
    return BackupSummary(
      exportedAt: DateTime.tryParse(json['exportedAt'] as String? ?? ''),
      accounts: _table(json, 'accounts').where(live).length,
      entries: _table(json, 'entries').where(live).length,
      cycles: _table(json, 'cycles').where(live).length,
    );
  }

  /// Replaces everything in the database with the backup's contents.
  /// All or nothing: it runs in one transaction, so a bad file leaves your
  /// data exactly as it was.
  static Future<void> restore(AppDatabase db, String text) async {
    final json = _parse(text);
    final version = json['schemaVersion'] as int? ?? 0;
    if (version > db.schemaVersion) {
      throw BackupException('This backup is from a newer version of the app. Update the app, then restore it.');
    }
    try {
      await db.transaction(() async {
        // Children before parents, because of the foreign keys.
        for (final t in <TableInfo>[db.entries, db.budgets, db.cycles, db.accounts, db.categories, db.prefs]) {
          await db.delete(t).go();
        }
        await db.batch((b) {
          b.insertAll(db.categories, [for (final r in _table(json, 'categories')) Category.fromJson(r)]);
          b.insertAll(db.accounts, [for (final r in _table(json, 'accounts')) Account.fromJson(r)]);
          b.insertAll(db.cycles, [for (final r in _table(json, 'cycles')) Cycle.fromJson(r)]);
          b.insertAll(db.entries, [for (final r in _table(json, 'entries')) Entry.fromJson(r)]);
          b.insertAll(db.budgets, [for (final r in _table(json, 'budgets')) Budget.fromJson(r)]);
          b.insertAll(db.prefs, [for (final r in _table(json, 'prefs')) Pref.fromJson(r)]);
        });
      });
    } on BackupException {
      rethrow;
    } catch (e) {
      // A row that doesn't fit (missing field, broken link): nothing changed.
      throw BackupException('That backup couldn’t be restored, so nothing was changed. ($e)');
    }
  }
}
