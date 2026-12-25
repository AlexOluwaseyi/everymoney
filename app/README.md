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

The version shown to people and the build number come from `version:` in
`pubspec.yaml` (`1.0.0+1` = version 1.0.0, build 1). Raise the build number
for every upload.

### Signing keys

Android and iOS each have their own key. They live in this folder on your
computer and **not in git**:

| | What |
|---|---|
| `.env.signing` | the Android passwords, and your Apple team and profile names |
| `signing/upload-keystore.jks` | the Android upload key |
| `signing/ios_distribution.key` | the iOS private key |
| `signing/ios_distribution.csr` | the request you give Apple to get a certificate for that key |

**Why not in git:** this repository is public. Anyone with the Android key
and its password could sign an app that phones accept as an update to yours.
Git also keeps every old version, so deleting a committed key doesn't take it
back. `.gitignore` covers all of the above; never `git add -f` them. Only
`.env.signing.example`, which has no values, is committed.

**Back them up now.** They exist only on this computer. Copy `.env.signing`
and the `signing/` folder to a password manager or an encrypted drive, and
keep the two together: the keystore is useless without its password. Without
a backup, a lost Android key means asking Google to reset it (if the app uses
Play App Signing), and people who installed an APK directly could never
update it. A lost iOS key only means making a new certificate.

On another computer, put the backed-up files in the same places. In a build
service, set environment variables with the names in `.env.signing.example`
instead; they win over the file. `ANDROID_KEYSTORE_PATH` can be a full path.

To start over with new keys (only if the app was never released), see
`.env.signing.example` for the settings. `keytool` comes with Android Studio,
in `/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin`. It asks
for a password:

```sh
mkdir -p signing
keytool -genkeypair -keystore signing/upload-keystore.jks -storetype PKCS12 -alias upload -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=EveryDay Mo"
openssl req -new -newkey rsa:2048 -nodes -sha256 -subj "/CN=EveryDay Mo" -keyout signing/ios_distribution.key -out signing/ios_distribution.csr
```

### Android

```sh
flutter build appbundle    # for the Play Store: build/app/outputs/bundle/release/
flutter build apk          # to install directly: build/app/outputs/flutter-apk/app-release.apk
```

With no Android values set, release builds are signed with the debug key: fine
for testing on your own phone, not for the Play Store. With only some set, the
build stops and says which are missing.

A phone that has a debug-signed copy won't take a release-signed one as an
update. Save a backup in the app (More → Data & backup), uninstall, install
the new one, then restore.

To see which key signed an APK (`CN=EveryDay Mo` is yours, `CN=Android Debug`
is the debug key):

```sh
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
  ~/Library/Android/sdk/build-tools/36.0.0/apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

### iOS

An Android key can't sign an iPhone app: Apple has to issue the certificate,
to a member of the paid Apple Developer Program. Once, at
[developer.apple.com/account](https://developer.apple.com/account):

1. **Join** the Apple Developer Program, if you haven't. Copy the **Team ID**
   under Membership details.
2. **Certificate.** Certificates → + → **Apple Distribution** → upload
   `signing/ios_distribution.csr` → download the `.cer` into `signing/`.
   Double-click it to add it to your login keychain, then add its private key:

   ```sh
   security import signing/ios_distribution.key -k ~/Library/Keychains/login.keychain-db -T /usr/bin/codesign
   ```

   `security find-identity -v -p codesigning` should now list
   "Apple Distribution: …".
3. **App IDs.** Identifiers → + → App IDs → App, with an explicit bundle ID,
   twice: `com.everydaymo.everydayMo` for the app and
   `com.everydaymo.everydayMo.QuickActionsWidget` for its home-screen widget.
   Turn on any capability the target has in Xcode under Signing &
   Capabilities, such as App Groups.
4. **Profiles.** Profiles → + → **App Store Connect**, once for each App ID,
   choosing the certificate from step 2. Download both and double-click them.
5. **Settings.** In `.env.signing`, fill in `IOS_TEAM_ID`, and the two
   profiles' names in `IOS_APP_PROFILE` and `IOS_WIDGET_PROFILE`.
6. **App record.** In [App Store Connect](https://appstoreconnect.apple.com),
   Apps → + → New App, with bundle ID `com.everydaymo.everydayMo`.

Then, for each release:

```sh
tool/build_ipa.sh          # build/ios/ipa/
```

Upload the `.ipa` with Apple's Transporter app. The certificate and profiles
last a year; renew them at the same place.

The script stops with a message if something is missing. The signing settings
apply only to its own build, so `flutter run`, simulator builds and
`flutter build ios --no-codesign` need none of this. To run on your own
iPhone, choose your team in Xcode (Runner → Signing & Capabilities), but don't
commit that change.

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
