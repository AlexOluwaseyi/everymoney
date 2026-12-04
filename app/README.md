# EveryDay Mo (Flutter)

Know every day if you are gaining or losing. A rewrite of EveryDay Mo in
Flutter for Android, iOS and the web. All data stays on the device; there is
no server.

## Run it

```sh
cd app
flutter pub get
flutter run -d chrome      # web
flutter run                # a connected Android phone or emulator
```

## After changing a database table

Drift generates code from `lib/data/db/tables.dart`. Regenerate it, then bump
`schemaVersion` in `app_database.dart` and add a migration step:

```sh
dart run build_runner build
```

The generated `app_database.g.dart` is committed, so a fresh checkout runs
without this step.

## Tests

```sh
flutter analyze
flutter test
```

## Layout

```
lib/
  main.dart                 app entry: ProviderScope + MaterialApp.router
  core/                     theme, router, money formatting, icons, shell
  data/
    db/                     drift tables, database, seed data
    repositories/           the only code that queries the database
    providers.dart          Riverpod providers screens read from
  features/<tab>/           one folder per tab (records, analysis, budgets,
                            accounts, more)
web/sqlite3.wasm,
web/drift_worker.js         SQLite for the browser. They must match the
                            sqlite3 and drift package versions in pubspec.lock;
                            re-download both when upgrading those packages.
```

## Key decisions

- **Money is stored in kobo as `int`**, never `double`, so sums are exact.
- **Saving is a transfer** to a savings account, so it never shows as spending.
- **Cycles start and end at a moment in time**, not on a date, so a new cycle
  can begin the minute salary lands.
- **Every row has a UUID, `updatedAt` and `deletedAt`** so a sync backend
  (Serverpod or similar) can be added later without reshaping data.
