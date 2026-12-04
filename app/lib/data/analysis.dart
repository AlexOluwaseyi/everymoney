import 'db/app_database.dart';
import 'models.dart';

/// Are you gaining or losing this period?
class Verdict {
  const Verdict({
    required this.income,
    required this.spent,
    required this.adjustmentsNet,
    required this.savedNet,
    required this.entryCount,
    this.investmentChange = 0,
  });

  final int income;
  final int spent;

  /// Balance checks: unrecorded spending is still spending, so it counts.
  final int adjustmentsNet;

  /// Net money moved into savings and investment accounts from everyday
  /// accounts (withdrawals back out are subtracted). Moving money there isn't
  /// spending, so it doesn't change [net]; it's shown as context.
  final int savedNet;
  final int entryCount;

  /// Investments going up (or down) in value. Shown beside the verdict, not
  /// in it: a market move isn't money you earned or spent this cycle.
  final int investmentChange;

  /// What you kept: positive means gaining.
  int get net => income - spent + adjustmentsNet;
  bool get gaining => net >= 0;
  bool get isEmpty => entryCount == 0;

  /// Share of income kept, or null with no income.
  double? get keptRate => income > 0 ? net / income : null;
}

const _stash = {AccountKind.savings, AccountKind.investment};

Verdict verdictOf(List<EntryView> entries) {
  var income = 0, spent = 0, adj = 0, saved = 0, value = 0;
  for (final v in entries) {
    final e = v.entry;
    switch (e.kind) {
      case EntryKind.income:
        income += e.amount;
      case EntryKind.expense:
        spent += e.amount;
      case EntryKind.adjustmentIn:
        adj += e.amount;
      case EntryKind.adjustmentOut:
        adj -= e.amount;
      case EntryKind.gain:
        value += e.amount;
      case EntryKind.loss:
        value -= e.amount;
      // Put in from outside: money put away, but not from your pay here.
      case EntryKind.topUp:
        saved += e.amount;
      case EntryKind.withdrawal:
        saved -= e.amount;
      case EntryKind.transfer:
        final fromStash = _stash.contains(v.account.kind);
        final toStash = v.toAccount != null && _stash.contains(v.toAccount!.kind);
        if (toStash && !fromStash) saved += e.amount;
        if (fromStash && !toStash) saved -= e.amount;
    }
  }
  return Verdict(
    income: income,
    spent: spent,
    adjustmentsNet: adj,
    savedNet: saved,
    investmentChange: value,
    entryCount: entries.length,
  );
}

class CategoryTotal {
  const CategoryTotal(this.category, this.amount);

  /// Null for entries whose category was removed.
  final Category? category;
  final int amount;
}

/// Totals per category for one kind (income or expense), largest first.
List<CategoryTotal> rankCategories(List<EntryView> entries, EntryKind kind) {
  assert(kind == EntryKind.income || kind == EntryKind.expense);
  final sums = <String?, int>{};
  final cats = <String?, Category?>{};
  for (final v in entries) {
    if (v.entry.kind != kind) continue;
    final id = v.category?.id;
    sums[id] = (sums[id] ?? 0) + v.entry.amount;
    cats[id] = v.category;
  }
  final list = [for (final MapEntry(:key, :value) in sums.entries) CategoryTotal(cats[key], value)]
    ..sort((a, b) => b.amount.compareTo(a.amount));
  return list;
}
