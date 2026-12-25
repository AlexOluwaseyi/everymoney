# Changelog

What changed in EveryDay Mo since it became a Flutter app (in [`app/`](app/)).
The original single-page app (`index.html`) isn't covered here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versions match `version:` in `app/pubspec.yaml`. While the app is below 1.0,
the middle number goes up for new features and the last one for fixes.

## [Unreleased]

### Added

- **Home-screen widgets** for Android and iPhone, with buttons to add income,
  an expense or an investment, and to open the app. They never show amounts.
  - Android: a square, a rectangle and a single row, which you can resize.
  - iPhone: small, medium and large, and a one-tap square for each action. On
    iOS 15 and 16, the version with every button comes in medium and large only.

### Changed

- Tapping a reminder while you're adding an entry keeps that entry open. With
  no accounts yet, it asks you to add one first.

## [0.2.0] - 2026-12-25

Build 2. Daily reminders ([#6]).

### Added

- **Daily reminders** to record the day's money, in the phone app. They come
  at 12:00, 17:00 and 22:00 unless you choose your own times in Settings →
  Daily reminders.
- Tapping a reminder opens a new entry.
- If notifications are blocked in your phone's settings, Settings says so and
  takes you to the right page to allow them.
- Records offers reminders once, after you add your first account. Your phone
  asks for permission only if you turn them on.
- **Arrive on time** (Android): without this permission, Android may deliver
  reminders up to an hour late. Settings shows the option when it's needed.
- On the web, Settings explains that reminders need the phone app: a browser
  can't show them once the page is closed.

### For developers

- Android now compiles against SDK 37 or later and uses core library
  desugaring. The minimum and target Android versions are unchanged.
- New Android permissions: `RECEIVE_BOOT_COMPLETED` and `SCHEDULE_EXACT_ALARM`.
- The database schema is unchanged (version 5).
- Reminders were checked on an Android 17 emulator and an iOS 27.2 simulator,
  not on a real iPhone. The blocked-notifications message was added after the
  Android check, and has only been tried on the simulator.

## [0.1.0] - 2026-12-04

Build 1. The first version of the Flutter app, for Android and the web, with
an iOS project that has no recorded iPhone check. It covers pull requests
[#1] to [#5], all merged the same day under this version number.

### Added

**Accounts and entries**

- Several accounts: banks, wallets, cash, savings, investments, debts you owe
  and money you've lent, each with a live balance.
- Income, expenses and transfers, with a calculator keypad. Moving money to
  savings is a transfer, so it never shows as spending.
- Put accounts in your own order, archive the ones you've stopped using, and
  leave any account out of your total ([#2]).

**Pay cycles and books**

- Cycles that start when your salary lands, not on a fixed date. You can
  backdate a start, or end a cycle without starting the next.
- Brought-forward and carried-forward balances, in total and per account.
- **Balance the books** against your real balances. A balanced cycle is
  locked, and the app asks before you change it.

**Understanding your money**

- Analysis: whether you're gaining or losing, income against spending over
  time, and your categories ranked.
- Budgets per category, which you can copy from the last cycle.
- Savings goals with a target and an optional date.
- A plan for the next cycle, based on your recent cycles, that you can adjust.

**Investments** ([#2])

- A page for every holding: what you put in, what you took out, what it's
  worth, and the gain or loss, with a chart of how it has grown.
- Update a value, top up, withdraw some or all, close a holding, or delete one
  added by mistake.
- An **Add investment** shortcut in Accounts ([#3]).

**Your data**

- Everything is stored on your device. Save a backup as a file or as text, and
  restore it later.
- Import a backup from the original EveryDay Mo. Importing the same backup
  twice adds nothing new.
- Import bank alerts or a CSV statement, and review the entries before adding
  them.

**Settings and the web app**

- Light and dark themes, a choice of eight currencies (this changes the
  symbol; amounts aren't converted), and your own categories.
- On the web, a loading screen that stays until the app is ready ([#4]).
- Plain web addresses, such as `/everymoney/records`. Old `/#/` links still
  work, and refreshing keeps you on the same page ([#5]).

### Known issues

- A backup saved from the web app on 4 December 2026 before [#2] went live
  can't be restored in later builds, including 0.2.0. The app says so and
  changes nothing. Backups from the original EveryDay Mo aren't affected.

### For developers

- Database schema: version 3 in [#1], version 5 from [#2] on
  (`accounts.investmentType` and `accounts.countInTotal`). Existing databases
  upgrade when the app opens.
- Needs Flutter 3.47 and Dart 3.14 or later. The iOS project targets iOS 15.0
  or later.
- Release builds for Android use your own key if `android/key.properties`
  exists. Otherwise they use the debug key, which is only for testing.
- Every push that changes `app/` is analysed, tested and built for the web.
  Changes to `app/` on `dev` are also published to
  [GitHub Pages](https://alexoluwaseyi.github.io/everymoney/).

[Unreleased]: https://github.com/AlexOluwaseyi/everymoney/compare/v0.2.0...dev
[0.2.0]: https://github.com/AlexOluwaseyi/everymoney/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/AlexOluwaseyi/everymoney/releases/tag/v0.1.0
[#1]: https://github.com/AlexOluwaseyi/everymoney/pull/1
[#2]: https://github.com/AlexOluwaseyi/everymoney/pull/2
[#3]: https://github.com/AlexOluwaseyi/everymoney/pull/3
[#4]: https://github.com/AlexOluwaseyi/everymoney/pull/4
[#5]: https://github.com/AlexOluwaseyi/everymoney/pull/5
[#6]: https://github.com/AlexOluwaseyi/everymoney/pull/6
