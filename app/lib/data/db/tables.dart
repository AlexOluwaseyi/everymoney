import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

/// Public because drift copies `uuid.v4()` into the generated file.
const uuid = Uuid();

/// What kind of place money sits in. Two kinds track money between you and
/// other people, and both move only by transfers, so neither ever counts as
/// income or spending:
/// - `debt`: money you owe (a loan app, a friend who lent you money). Its
///   balance is negative. Paying it down is a transfer *into* it.
/// - `lent`: money owed to you (a loan you gave). Its balance is positive.
///   Lending more is a transfer into it; being paid back is a transfer out
///   of it into the account the money lands in.
///
/// Stored by name, so renaming a value needs its rows updated (see
/// AppDatabase's beforeOpen).
enum AccountKind {
  bank,
  wallet,
  cash,
  savings,
  investment,
  debt,
  lent;

  /// Debts are typed as a positive amount but stored negative.
  bool get isDebt => this == debt;
}

enum CategoryKind { income, expense }

/// Adjustments are created by "Balance the books" when an account's real
/// balance differs from what the records say: `adjustmentIn` when there is
/// more money than recorded, `adjustmentOut` when there is less (usually
/// spending you forgot to record). They have no category.
enum EntryKind {
  income,
  expense,
  transfer,
  adjustmentIn,
  adjustmentOut,

  /// An investment went up or down in value ("Update value"). It changes the
  /// account's balance but isn't income or spending, so it doesn't decide
  /// whether you gained or lost in a cycle; it's reported separately.
  gain,
  loss,

  /// Money put into an investment from outside the app's accounts: you paid
  /// it in your investment app (or it came from an account you don't track)
  /// and just want it recorded. It raises what you've put in, but it isn't
  /// income, so it doesn't decide whether you gained or lost in a cycle.
  topUp,

  /// Money taken out of an investment to somewhere outside the app's
  /// accounts (cashed out to an account you don't track). The mirror of
  /// [topUp]: not spending, so it doesn't decide whether you gained or lost.
  /// (Withdrawing into one of your accounts is a transfer.)
  withdrawal;

  bool get isAdjustment => this == adjustmentIn || this == adjustmentOut;
  bool get isValueChange => this == gain || this == loss;

  /// Made by the app (balance checks, value updates), not typed in the
  /// entry editor. They can only be removed.
  bool get isSystem => isAdjustment || isValueChange;
}

/// Columns every synced table shares. They are not needed while data lives
/// only on the device, but they make adding a sync backend later (Serverpod,
/// Supabase…) a matter of shipping rows, not reshaping data:
/// - UUID ids can be created offline on any device without clashing.
/// - `updatedAt` tells a sync engine which copy is newer.
/// - `deletedAt` is a "soft delete": the row stays so the deletion can sync.
mixin SyncColumns on Table {
  TextColumn get id => text().clientDefault(() => uuid.v4())();
  DateTimeColumn get createdAt => dateTime().clientDefault(DateTime.now)();
  DateTimeColumn get updatedAt => dateTime().clientDefault(DateTime.now)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Accounts extends Table with SyncColumns {
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get kind => textEnum<AccountKind>()();

  /// Bank or app, e.g. "GTBank" or "OPay". Optional.
  TextColumn get institution => text().nullable()();

  /// Balance on [openingAt], in kobo (minor units). Everything after that is
  /// worked out from entries.
  IntColumn get openingBalance => integer().withDefault(const Constant(0))();
  DateTimeColumn get openingAt => dateTime()();

  IntColumn get colorValue => integer()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// A savings goal: the amount this account should reach (kobo) and,
  /// optionally, by when. Null on ordinary accounts.
  IntColumn get goalTarget => integer().nullable()();
  DateTimeColumn get goalDueAt => dateTime().nullable()();

  /// Investments only: what it is (stocks, T-bills, crypto…). The platform
  /// it's held on is [institution].
  TextColumn get investmentType => text().nullable()();

  /// Off for accounts you record but don't count as your money (an
  /// investment, a savings pot you leave alone): they stay out of the total,
  /// the books, and Records/Analysis unless money moves to or from an
  /// account that counts.
  BoolColumn get countInTotal => boolean().withDefault(const Constant(true))();
}

class Categories extends Table with SyncColumns {
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get kind => textEnum<CategoryKind>()();

  /// Key into `categoryIcons` (see core/icons.dart).
  TextColumn get iconKey => text()();
  IntColumn get colorValue => integer()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// A pay cycle. Boundaries are full timestamps, not dates, so a new cycle can
/// start at the exact moment salary lands, even mid-day.
class Cycles extends Table with SyncColumns {
  DateTimeColumn get startAt => dateTime()();

  /// Null while the cycle is still running.
  DateTimeColumn get endAt => dateTime().nullable()();

  /// Set once the books for this cycle have been balanced and locked.
  DateTimeColumn get reconciledAt => dateTime().nullable()();
}

class Entries extends Table with SyncColumns {
  TextColumn get kind => textEnum<EntryKind>()();

  /// Always positive, in kobo. The [kind] says which way it moves.
  // ignore: recursive_getters (drift's documented way to write a CHECK)
  IntColumn get amount => integer().check(amount.isBiggerThanValue(0))();

  /// Income goes into, expenses come out of, transfers leave this account.
  @ReferenceName('outgoingEntries')
  TextColumn get accountId => text().references(Accounts, #id)();

  /// Only for transfers: where the money arrives.
  @ReferenceName('incomingTransfers')
  TextColumn get toAccountId => text().nullable().references(Accounts, #id)();

  /// Income and expense only. Transfers have no category, which is why
  /// saving into PiggyVest never counts as spending.
  TextColumn get categoryId => text().nullable().references(Categories, #id)();

  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// Normally an entry belongs to whichever cycle its time falls in. Setting
  /// this pins it to a different cycle ("this was really last cycle's money").
  TextColumn get cycleId => text().nullable().references(Cycles, #id)();
}

/// Small key/value settings: currency, last account used, theme…
class Prefs extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// A spending limit for one expense category in one period.
///
/// [periodKey] says which period: `cycle:<cycle id>` for a pay cycle, or
/// `month:2026-12` while no cycles exist. Limits are per period (not one
/// standing limit), so changing this cycle's budget never rewrites how past
/// cycles did; "Copy from last cycle" makes setting them up a single tap.
@TableIndex(name: 'budgets_period', columns: {#periodKey})
class Budgets extends Table with SyncColumns {
  TextColumn get categoryId => text().references(Categories, #id)();
  TextColumn get periodKey => text()();

  // ignore: recursive_getters (drift's documented way to write a CHECK)
  IntColumn get limitAmount => integer().check(limitAmount.isBiggerOrEqualValue(0))();
}
