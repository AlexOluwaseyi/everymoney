import 'package:drift/drift.dart';

import '../core/dates.dart';
import 'db/app_database.dart';
import 'repositories/books_repository.dart';

/// What you've put into an investment, what you've taken out, and what
/// it's worth now.
class InvestmentSummary {
  const InvestmentSummary({required this.putIn, required this.value, this.takenOut = 0});

  /// Everything that went in: the starting amount, top-ups, transfers in.
  final int putIn;

  /// Everything that came out: withdrawals and transfers out.
  final int takenOut;

  /// Its balance now.
  final int value;

  /// Worth now plus what you took out, minus what you put in. A holding you
  /// cashed out completely still shows what it made.
  int get gain => value + takenOut - putIn;

  /// Gain as a share of what you put in, or null if nothing was put in.
  double? get rate => putIn > 0 ? gain / putIn : null;

  InvestmentSummary operator +(InvestmentSummary o) =>
      InvestmentSummary(putIn: putIn + o.putIn, value: value + o.value, takenOut: takenOut + o.takenOut);
}

/// How [e] changes account [a]'s balance (0 if it doesn't touch it).
int _effectOn(Account a, Entry e) {
  if (e.accountId != a.id && e.toAccountId != a.id) return 0;
  return switch (e.kind) {
    EntryKind.transfer => e.toAccountId == a.id ? e.amount : -e.amount,
    EntryKind.income || EntryKind.adjustmentIn || EntryKind.gain || EntryKind.topUp => e.amount,
    EntryKind.expense || EntryKind.adjustmentOut || EntryKind.loss || EntryKind.withdrawal => -e.amount,
  };
}

bool _counts(Account a, Entry e) => e.deletedAt == null && !e.occurredAt.isBefore(a.openingAt);

/// Works out [InvestmentSummary] from an account's balance and its entries,
/// counting entries from the account's opening time on. Gains and losses
/// change only the value; every other movement is money in or out.
InvestmentSummary investmentSummary(Account a, int balance, Iterable<Entry> entries) {
  var putIn = a.openingBalance, takenOut = 0;
  for (final e in entries) {
    if (!_counts(a, e) || e.kind.isValueChange) continue;
    final d = _effectOn(a, e);
    if (d > 0) putIn += d;
    if (d < 0) takenOut -= d;
  }
  return InvestmentSummary(putIn: putIn, value: balance, takenOut: takenOut);
}

/// An investment at one moment: what it was worth and how much had been put
/// in by then, less what had been taken out (so the gap is the gain).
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
  final mine = entries.where((e) => _counts(a, e) && _effectOn(a, e) != 0).toList()
    ..sort((x, y) => x.occurredAt.compareTo(y.occurredAt));

  var value = a.openingBalance, putIn = a.openingBalance;
  final points = [ValuePoint(a.openingAt, value, putIn)];
  for (final e in mine) {
    final delta = _effectOn(a, e);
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
    final current = await valueAt(accountId, when);
    final diff = newValue - current;
    if (diff == 0) return 0;
    await _db
        .into(_db.entries)
        .insert(
          EntriesCompanion.insert(
            kind: diff > 0 ? EntryKind.gain : EntryKind.loss,
            amount: diff.abs(),
            accountId: accountId,
            occurredAt: when,
            note: Value('Value update ${fmtDate(when)}'),
          ),
        );
    return diff;
  });

  /// What [accountId] is worth at [at], by the records.
  Future<int> valueAt(String accountId, DateTime at) async {
    final ledger = await BooksRepository(_db).ledgerUntil(at.add(const Duration(seconds: 1)));
    return ledger.accounts.firstWhere((l) => l.account.id == accountId).cf;
  }

  /// Takes [amount] out of an investment at [at]: into [toAccountId] (a
  /// transfer) or, when that is null, to somewhere outside the app.
  ///
  /// If [amount] is more than the records say it's worth, it must have grown
  /// since the last value update: the difference is recorded as a gain
  /// first, so the investment never goes below zero. Returns that gain.
  Future<int> withdraw(String accountId, int amount, {required DateTime at, String? toAccountId, String note = ''}) =>
      _db.transaction(() async {
        if (amount <= 0) throw ArgumentError('Amount must be above zero');
        final locked = await BooksRepository.lockedAt(_db, at);
        if (locked != null) throw CycleLockedException(locked);
        final current = await valueAt(accountId, at);
        final extra = amount > current ? await updateValue(accountId, amount, at: at) : 0;
        await _db
            .into(_db.entries)
            .insert(
              EntriesCompanion.insert(
                kind: toAccountId == null ? EntryKind.withdrawal : EntryKind.transfer,
                amount: amount,
                accountId: accountId,
                toAccountId: Value(toAccountId),
                occurredAt: at,
                note: Value(note.trim()),
              ),
            );
        return extra;
      });
}
