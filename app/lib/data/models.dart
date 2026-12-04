import 'db/app_database.dart';

/// An account plus its live balance (in kobo).
class AccountWithBalance {
  const AccountWithBalance(this.account, this.balance);
  final Account account;
  final int balance;
}

/// An entry joined with the rows it points to, ready to display.
class EntryView {
  const EntryView({required this.entry, required this.account, this.toAccount, this.category});
  final Entry entry;
  final Account account;
  final Account? toAccount;
  final Category? category;

  /// How this entry changes [accountId]'s balance, or the "headline" effect
  /// when [accountId] is null: + for income, − for expense, 0 for a transfer
  /// (it moves money but you are no richer or poorer).
  int signedAmount({String? accountId}) {
    final a = entry.amount;
    return switch (entry.kind) {
      EntryKind.income || EntryKind.adjustmentIn || EntryKind.gain || EntryKind.topUp => a,
      EntryKind.expense || EntryKind.adjustmentOut || EntryKind.loss || EntryKind.withdrawal => -a,
      EntryKind.transfer when accountId == null => 0,
      EntryKind.transfer => entry.toAccountId == accountId ? a : -a,
    };
  }
}

/// What the entry editor hands to the repository to save.
class EntryDraft {
  const EntryDraft({
    this.id,
    required this.kind,
    required this.amount,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    required this.occurredAt,
    this.note = '',
    this.cycleId,
  });

  /// Null for a new entry.
  final String? id;
  final EntryKind kind;
  final int amount;
  final String accountId;
  final String? toAccountId;
  final String? categoryId;
  final DateTime occurredAt;
  final String note;

  /// Pins the entry to a cycle other than the one its time falls in.
  /// Null means "count it by its date", which is almost always right.
  final String? cycleId;
}

/// Income and spending for a period. Transfers are left out (moving money
/// between your own accounts is neither), and so are balance-check
/// adjustments, which the Books card shows on their own line.
class PeriodTotals {
  const PeriodTotals({required this.income, required this.expense});
  final int income;
  final int expense;
  int get net => income - expense;

  static PeriodTotals of(Iterable<EntryView> entries) {
    var i = 0, e = 0;
    for (final v in entries) {
      switch (v.entry.kind) {
        case EntryKind.income:
          i += v.entry.amount;
        case EntryKind.expense:
          e += v.entry.amount;
        case EntryKind.transfer ||
              EntryKind.adjustmentIn ||
              EntryKind.adjustmentOut ||
              EntryKind.gain ||
              EntryKind.loss ||
              EntryKind.topUp ||
              EntryKind.withdrawal:
          break;
      }
    }
    return PeriodTotals(income: i, expense: e);
  }
}
