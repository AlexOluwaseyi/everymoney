import 'dart:math';

import 'db/app_database.dart';
import 'models.dart';

/// Accounts whose money you can spend day to day. Savings, investments,
/// debts and money lent out are left out of "cash you have".
const spendableKinds = {AccountKind.bank, AccountKind.wallet, AccountKind.cash};

/// What a typical finished period looked like (averages, in kobo).
class PeriodHabits {
  const PeriodHabits({
    required this.periods,
    required this.income,
    required this.spending,
    required this.saving,
    required this.debtRepayments,
  });

  /// How many finished periods the averages come from (0 = no history).
  final int periods;
  final int income;
  final int spending;

  /// Net money moved from spendable accounts into savings/investments.
  final int saving;

  /// Net money moved from spendable accounts into debt accounts.
  final int debtRepayments;

  static const none = PeriodHabits(periods: 0, income: 0, spending: 0, saving: 0, debtRepayments: 0);
}

/// Averages over finished periods (each a list of its entries).
PeriodHabits habitsOf(List<List<EntryView>> finished) {
  if (finished.isEmpty) return PeriodHabits.none;
  var income = 0, spending = 0, saving = 0, debt = 0;
  for (final period in finished) {
    for (final v in period) {
      final e = v.entry;
      switch (e.kind) {
        case EntryKind.income:
          income += e.amount;
        case EntryKind.expense:
          spending += e.amount;
        case EntryKind.transfer:
          final from = v.account.kind, to = v.toAccount?.kind;
          final fromSpendable = spendableKinds.contains(from), toSpendable = spendableKinds.contains(to);
          if (fromSpendable && !toSpendable && (to == AccountKind.savings || to == AccountKind.investment)) {
            saving += e.amount;
          } else if (!fromSpendable && toSpendable && (from == AccountKind.savings || from == AccountKind.investment)) {
            saving -= e.amount;
          } else if (fromSpendable && to == AccountKind.debt) {
            debt += e.amount;
          }
        case EntryKind.adjustmentIn ||
              EntryKind.adjustmentOut ||
              EntryKind.gain ||
              EntryKind.loss ||
              // Paid from outside the app, so not out of the money planned here.
              EntryKind.topUp ||
              EntryKind.withdrawal:
          break;
      }
    }
  }
  final n = finished.length;
  return PeriodHabits(
    periods: n,
    income: (income / n).round(),
    spending: (spending / n).round(),
    saving: max(0, (saving / n).round()),
    debtRepayments: (debt / n).round(),
  );
}

class PlanLine {
  const PlanLine(this.label, this.amount, {this.note});
  final String label;

  /// Signed: money coming in is positive, going out negative.
  final int amount;
  final String? note;
}

class Plan {
  const Plan(this.lines, {required this.income});
  final List<PlanLine> lines;
  final int income;

  /// Projected spendable cash at the end of the next period.
  int get end => lines.fold(0, (s, l) => s + l.amount);
  bool get short => end < 0;

  /// Less than a tenth of income to spare.
  bool get tight => !short && end < income / 10;
}

/// Projects the end of the next period:
///
///   cash you have now − what's still to spend this period
///   + expected income − planned spending − saving − debt repayments.
Plan buildPlan({
  required int cashNow,
  required int stillToSpend,
  required int income,
  required int spending,
  required int saving,
  required int debtRepayments,
  String unit = 'period',
}) =>
    Plan([
      PlanLine('Cash you have now', cashNow, note: 'bank, wallet and cash accounts'),
      if (stillToSpend > 0) PlanLine('Still to spend this $unit', -stillToSpend, note: 'what’s left of your usual spending or budgets'),
      PlanLine('Expected income', income),
      PlanLine('Planned spending', -spending),
      if (saving > 0) PlanLine('Savings & investing', -saving),
      if (debtRepayments > 0) PlanLine('Debt repayments', -debtRepayments),
    ], income: income);
