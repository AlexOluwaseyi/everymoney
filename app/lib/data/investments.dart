import 'package:drift/drift.dart';

import '../core/dates.dart';
import 'db/app_database.dart';
import 'repositories/books_repository.dart';

/// What you've put into an investment and what it's worth now.
class InvestmentSummary {
  const InvestmentSummary({required this.putIn, required this.value});

  /// Money moved in (opening balance + transfers in − transfers out).
  final int putIn;

  /// Its balance: what you put in plus every recorded gain and loss.
  final int value;

  int get gain => value - putIn;

  /// Gain as a share of what you put in, or null if nothing was put in.
  double? get rate => putIn > 0 ? gain / putIn : null;
}

/// Works out [InvestmentSummary] from an account's balance and its entries.
/// Value changes (gain/loss entries) are the only difference between the
/// two, so `putIn = value − (gains − losses)`, counting entries from the
/// account's opening time on.
InvestmentSummary investmentSummary(Account a, int balance, Iterable<Entry> entries) {
  var change = 0;
  for (final e in entries) {
    if (e.deletedAt != null || e.accountId != a.id || e.occurredAt.isBefore(a.openingAt)) continue;
    if (e.kind == EntryKind.gain) change += e.amount;
    if (e.kind == EntryKind.loss) change -= e.amount;
  }
  return InvestmentSummary(putIn: balance - change, value: balance);
}

/// An investment at one moment: what it was worth and how much had been put
/// in by then.
class ValuePoint {
  const ValuePoint(this.at, this.value, this.putIn);
  final DateTime at;
  final int value;
  final int putIn;

  int get gain => value - putIn;
}

/// How an investment grew: one point at its opening, then one after every
/// change (top-ups and withdrawals move both lines; value updates move only
/// the value). Same counting rule as [investmentSummary], so the last point
/// matches the account's balance.
List<ValuePoint> valueHistory(Account a, Iterable<Entry> entries) {
  final mine = entries
      .where((e) =>
          e.deletedAt == null &&
          (e.accountId == a.id || e.toAccountId == a.id) &&
          !e.occurredAt.isBefore(a.openingAt))
      .toList()
    ..sort((x, y) => x.occurredAt.compareTo(y.occurredAt));

  var value = a.openingBalance, putIn = a.openingBalance;
  final points = [ValuePoint(a.openingAt, value, putIn)];
  for (final e in mine) {
    final incoming = e.toAccountId == a.id && e.kind == EntryKind.transfer;
    final delta = switch (e.kind) {
      EntryKind.transfer => incoming ? e.amount : -e.amount,
      EntryKind.income || EntryKind.adjustmentIn || EntryKind.gain || EntryKind.topUp => e.amount,
      EntryKind.expense || EntryKind.adjustmentOut || EntryKind.loss => -e.amount,
    };
    value += delta;
    if (!e.kind.isValueChange) putIn += delta;
    // Several changes at the same moment make one point.
    if (points.last.at == e.occurredAt) points.removeLast();
    points.add(ValuePoint(e.occurredAt, value, putIn));
  }
  return points;
}

class InvestmentRepository {
  InvestmentRepository(this._db);
  final AppDatabase _db;

  /// Records that [accountId] is now worth [newValue] (kobo): the difference
  /// from its current balance becomes one gain or loss entry, now.
  /// Returns the difference (0 if nothing changed).
  Future<int> updateValue(String accountId, int newValue, {DateTime? at}) => _db.transaction(() async {
        final when = at ?? DateTime.now();
        final locked = await BooksRepository.lockedAt(_db, when);
        if (locked != null) throw CycleLockedException(locked);
        final ledger = await BooksRepository(_db).ledgerUntil(when.add(const Duration(seconds: 1)));
        final current = ledger.accounts.firstWhere((l) => l.account.id == accountId).cf;
        final diff = newValue - current;
        if (diff == 0) return 0;
        await _db.into(_db.entries).insert(EntriesCompanion.insert(
              kind: diff > 0 ? EntryKind.gain : EntryKind.loss,
              amount: diff.abs(),
              accountId: accountId,
              occurredAt: when,
              note: Value('Value update ${fmtDate(when)}'),
            ));
        return diff;
      });
}
