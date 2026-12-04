import 'db/app_database.dart';

/// One account's books for a period.
class AccountLedger {
  AccountLedger(this.account);
  final Account account;

  /// Brought forward: the balance at the moment the period started.
  int bf = 0;

  /// Everything that came into / went out of this account during the period,
  /// including transfers and balance checks.
  int moneyIn = 0;
  int moneyOut = 0;

  /// Carried forward: the balance at the moment the period ended.
  int get cf => bf + moneyIn - moneyOut;

  bool get touched => bf != 0 || moneyIn != 0 || moneyOut != 0;
}

/// The books for a period, across all accounts.
class PeriodLedger {
  PeriodLedger(this.accounts);
  final List<AccountLedger> accounts;

  int income = 0;
  int spent = 0;
  int adjustmentsIn = 0;
  int adjustmentsOut = 0;
  int gains = 0;
  int losses = 0;

  /// Money put into investments from outside the app's accounts.
  int topUps = 0;

  /// Money taken out of investments to outside the app's accounts.
  int withdrawals = 0;

  /// Transfers between the accounts in these books and accounts left out of
  /// them (accounts that don't count in the total, like an investment you
  /// keep apart). Topping one up from your bank is money leaving the books.
  int movedIn = 0;
  int movedOut = 0;
  int get movedNet => movedIn - movedOut;

  int get bf => accounts.fold(0, (s, a) => s + a.bf);
  int get cf => accounts.fold(0, (s, a) => s + a.cf);
  int get adjustmentsNet => adjustmentsIn - adjustmentsOut;
  int get valueChangeNet => gains - losses;

  /// Transfers move money between your own accounts, so across all accounts
  /// they cancel out. That is why this identity always holds:
  /// c/f = b/f + income − spent ± balance checks ± investment value
  ///       + investment top-ups from outside − withdrawals to outside
  ///       ± transfers to/from accounts left out of the books.
  int get cfFromFlows => bf + income - spent + adjustmentsNet + valueChangeNet + topUps - withdrawals + movedNet;
}

/// Works out the books for `[start, end)`, for [accounts] only: entries on
/// other accounts are ignored, and transfers to or from them count as money
/// moved out of or into these books. A null [start] means "from the
/// beginning", a null [end] means "with no end" (includes future-dated entries).
///
/// The rule for an account's balance at a moment T:
///
///     balance(T) = opening balance + (entries before T) − (entries before opening time)
///
/// For T after the opening time that is the opening balance plus everything
/// since. For T before it, it works backwards from the opening balance. Either
/// way, `balance(T2) − balance(T1)` is exactly the entries between T1 and T2,
/// so one period's c/f is always the next period's b/f.
///
/// Times, not cycle pins, decide b/f and c/f: they describe where the money
/// actually was. Pins only change which cycle's income/spending an entry is
/// counted in.
PeriodLedger computeLedger({
  required List<Account> accounts,
  required List<Entry> entries,
  DateTime? start,
  DateTime? end,
}) {
  final byId = {for (final a in accounts) a.id: AccountLedger(a)};
  for (final l in byId.values) {
    l.bf = l.account.openingBalance;
  }
  final ledger = PeriodLedger(byId.values.toList());

  bool before(DateTime t, DateTime? limit) => limit != null && t.isBefore(limit);

  /// Applies [amount] (signed) to one account for an entry at time [t].
  void apply(String accountId, int amount, DateTime t) {
    final l = byId[accountId];
    if (l == null) return;
    // Opening-time correction: entries before the opening are already in it.
    if (t.isBefore(l.account.openingAt)) l.bf -= amount;
    if (before(t, start)) {
      l.bf += amount;
    } else if (end == null || t.isBefore(end)) {
      if (amount > 0) {
        l.moneyIn += amount;
      } else {
        l.moneyOut -= amount;
      }
    }
  }

  for (final e in entries) {
    if (e.deletedAt != null) continue;
    final t = e.occurredAt, a = e.amount;
    switch (e.kind) {
      case EntryKind.income || EntryKind.adjustmentIn || EntryKind.gain || EntryKind.topUp:
        apply(e.accountId, a, t);
      case EntryKind.expense || EntryKind.adjustmentOut || EntryKind.loss || EntryKind.withdrawal:
        apply(e.accountId, -a, t);
      case EntryKind.transfer:
        apply(e.accountId, -a, t);
        if (e.toAccountId != null) apply(e.toAccountId!, a, t);
    }
    final inWindow = !before(t, start) && (end == null || t.isBefore(end));
    final fromHere = byId.containsKey(e.accountId);
    if (inWindow && e.kind == EntryKind.transfer) {
      final toHere = e.toAccountId != null && byId.containsKey(e.toAccountId);
      if (fromHere && !toHere) ledger.movedOut += a;
      if (!fromHere && toHere) ledger.movedIn += a;
    } else if (inWindow && fromHere) {
      switch (e.kind) {
        case EntryKind.income:
          ledger.income += a;
        case EntryKind.expense:
          ledger.spent += a;
        case EntryKind.adjustmentIn:
          ledger.adjustmentsIn += a;
        case EntryKind.adjustmentOut:
          ledger.adjustmentsOut += a;
        case EntryKind.gain:
          ledger.gains += a;
        case EntryKind.loss:
          ledger.losses += a;
        case EntryKind.topUp:
          ledger.topUps += a;
        case EntryKind.withdrawal:
          ledger.withdrawals += a;
        case EntryKind.transfer:
          break;
      }
    }
  }
  return ledger;
}
