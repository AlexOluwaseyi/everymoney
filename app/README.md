# EveryDay Mo (Flutter)

Know every day if you are gaining or losing. A rewrite of EveryDay Mo in
Flutter for Android, iOS and the web. All data stays on the device; there is
no server.

## What it does

- **Accounts:** banks, wallets, cash, savings, investments, debts you owe and
  money you've lent, each with a live balance.
  Put them in your own order, and leave any out of the total (an
  investment, a savings pot you don't touch): they're still recorded, but
  stay out of the total, the books and Records unless money moves to or from
  an account that counts.
- **Entries:** income, expenses and transfers, with a calculator keypad.
  Saving to PiggyVest is a transfer, never spending.
- **Pay cycles** that start whenever your salary lands, not on a fixed date.
- **Books:** brought-forward and carried-forward balances per cycle and per
  account, and "Balance the books" against your real balances (then locked).
- **Analysis:** gaining or losing each cycle, income vs spending over time,
  categories ranked.
- **Budgets** per category per cycle, copied forward in one tap.
- **Investments:** every holding (platform and type, as in the original)
  with what you put in, what it's worth, the gain or loss and its return.
  Update the value, record top-ups and withdrawals (made in your investment
  app, or to and from one of your accounts), close a cashed-out holding
  (keeping what it made), delete one added by mistake, and see how each one
  has grown.
- **Goals** and a **plan** for the next cycle.
- **Backup / restore**, import from the original EveryDay Mo, and import of
  bank alerts and CSV statements.
- **Daily reminders** (phone app) to record the day's money: 12:00, 17:00
  and 22:00 by default, or your own times. Tapping one opens a new entry.
- **Home-screen widgets** (phone app) to add income, an expense or an
  investment in one tap.
- **Settings:** reminders, theme, currency, and your own categories.

## Run it

```sh
cd app
flutter pub get
flutter run -d chrome      # web
flutter run                # a connected Android phone or emulator
```

After pulling changes while it's running, press `R` (hot restart), not `r`.

## Tests

```sh
flutter analyze
flutter test
```

Tests run against a real in-memory SQLite database. `test/helpers.dart`
explains how widget tests talk to it (`pumpApp(seed: …)`, `settleWithDb`).
`test/fixtures/` holds a real backup from the original app, used to check the
import against the balances the original app showed.

## Changing the database

Tables are in `lib/data/db/tables.dart`. To change them:

1. Edit the tables and bump `schemaVersion` in `app_database.dart`.
2. `dart run build_runner build`
3. `dart run drift_dev make-migrations` (saves the new schema to
   `drift_schemas/` and generates steps and tests)
4. Write the `fromNToM` step in `app_database.dart`'s `stepByStep`.
5. `flutter test test/drift` proves old data survives the upgrade.

## Release builds

### Android

Create an upload key once and keep it somewhere safe and private (losing it
means you can't update the app on the Play Store):

```sh
keytool -genkey -v -keystore ~/everyday-mo-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `android/key.properties` (it's in `.gitignore`; never commit it):

```
storePassword=…
keyPassword=…
keyAlias=upload
storeFile=/Users/you/everyday-mo-upload.jks
```

Build:

```sh
flutter build appbundle    # for the Play Store: build/app/outputs/bundle/release/
flutter build apk          # to install directly: build/app/outputs/flutter-apk/app-release.apk
```

Without `key.properties`, release builds are signed with the debug key: fine
for testing on your own phone, not for the Play Store.

The version shown to people and the build number come from `version:` in
`pubspec.yaml` (`1.0.0+1` = version 1.0.0, build 1). Raise the build number
for every upload.

### Web

```sh
flutter build web --release --no-web-resources-cdn
```

Upload `build/web/` to any static host.

- **Netlify or Cloudflare Pages:** `web/_headers` is copied into the build
  and turns on the faster storage (OPFS). `--no-web-resources-cdn` is needed
  for that, because those headers block files from other sites.
- **GitHub Pages** can't set headers; the app still works (it uses IndexedDB).
  If the site lives under a path, add `--base-href /repo-name/`.
- Addresses are plain paths (`/accounts`, no `#`), so the host must send
  unknown paths to the app. GitHub Pages: copy `index.html` to `404.html`
  (the deploy workflow does). Netlify or Cloudflare Pages: a `_redirects`
  file with `/* /index.html 200`.
- Each browser keeps its own data. Remind people to save a backup.

## Home-screen widgets

Buttons for adding income, an expense or an investment, and a way to open the
app. They show no amounts, since anyone who sees the phone sees the home
screen. The widgets are native code and do nothing but open these links:

| Link | Opens |
| --- | --- |
| `everydaymo://app/records` | the app, on Records (a half-typed entry is left open) |
| `everydaymo://app/entry/new?kind=income` | a new income entry |
| `everydaymo://app/entry/new?kind=expense` | a new expense entry |
| `everydaymo://app/more/investments?add=1` | Investments, with the add form open |

- The Android and iPhone widgets share these, so change them together with
  `lib/core/app_links.dart`. Any other `everydaymo://` link just opens Records.
- `lib/features/links/app_links.dart` opens them. A new entry goes on top of
  the page you were on, so closing it goes back there (Records, if the link
  started the app). Tapping again never opens a second one. With no account
  yet, it asks for an account first, like the app's own "+".
- **Android:** `QuickAddWidget.kt`, with layouts in `res/layout/widget_*.xml`.
  The picker offers square (2×2), wide (4×2) and one row (4×1); each can be
  resized and changes its layout to suit. Test links in a **release** build:
  debug builds accept links that release builds ignore (they must be declared
  in `AndroidManifest.xml`).

## Icons and launch screen

Generated from `assets/icon/icon.png` (configured in `pubspec.yaml`):

```sh
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

## Layout

```
lib/
  main.dart                 app entry: theme, currency, router
  core/                     theme, router, money, dates, cycles, icons
  data/
    db/                     drift tables, database, migrations, seed data
    repositories/           the only code that writes to the database
    backup/ import/         backup format, old-app import, statement parsing
    ledger.dart …           plain-Dart money rules (ledger, analysis, plan,
                            goals, investments), tested without Flutter
    providers.dart          Riverpod providers screens read from
  features/<area>/          screens, one folder per area
web/sqlite3.wasm,
web/drift_worker.js         SQLite for the browser. They must match the
                            sqlite3 and drift versions in pubspec.lock;
                            re-download both when upgrading those packages.
```

## Key decisions

- **Money is stored in kobo as `int`**, never `double`, so sums are exact.
- **Saving is a transfer** to a savings account, so it never shows as spending.
- **Cycles start and end at a moment in time**, not on a date.
- **b/f and c/f follow one rule**, so a cycle's c/f is always the next one's b/f.
- **Every row has a UUID, `updatedAt` and `deletedAt`**, so a sync backend
  (Serverpod or similar) can be added later without reshaping data.
