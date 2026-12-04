import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../db/app_database.dart';
import 'backup.dart';

/// What an import did, to show the person afterwards.
class LegacyReport {
  int accounts = 0;
  int entries = 0;
  int transfersPaired = 0;
  int transfersToOutside = 0;
  int cycles = 0;
  int budgets = 0;
  int skipped = 0;
  bool cyclesSkipped = false;

  List<String> get lines => [
        '$accounts account${accounts == 1 ? '' : 's'} and $entries entr${entries == 1 ? 'y' : 'ies'} imported.',
        if (transfersPaired > 0) '$transfersPaired pair${transfersPaired == 1 ? '' : 's'} of “Transfer in/out” joined into transfers.',
        if (transfersToOutside > 0)
          '$transfersToOutside one-sided transfer${transfersToOutside == 1 ? '' : 's'} linked to “Outside accounts (imported)”.',
        if (cycles > 0) '$cycles cycle${cycles == 1 ? '' : 's'} imported.',
        if (cyclesSkipped) 'Your old cycles were not imported because this app already has cycles.',
        if (budgets > 0) '$budgets budget limit${budgets == 1 ? '' : 's'} set for the current period.',
        if (skipped > 0) '$skipped item${skipped == 1 ? '' : 's'} skipped (no amount or no date).',
      ];
}

/// Imports a backup from the original single-page EveryDay Mo (the text from
/// its Settings → "Copy backup", shaped `{"p": {...}, "m": {...}}`).
///
/// The old app kept savings goals, investment holdings, debts and IOUs as
/// separate lists. Here every place money sits is an account, so each of
/// those becomes an account and the old "Savings"/"Investment"/"Debt
/// repayment" entries become transfers into it. That keeps them out of
/// income and spending, as the old app did.
///
/// Every imported row gets an id built from its old id ("legacy:…") and is
/// inserted with "insert or ignore", so importing the same backup twice adds
/// nothing the second time.
abstract final class LegacyImport {
  /// True if [text] looks like an old-app backup (not a new-format one).
  static bool looksLike(String text) {
    try {
      final j = jsonDecode(text);
      return j is Map && j['p'] is Map && j['m'] is Map;
    } on FormatException {
      return false;
    }
  }

  static Future<LegacyReport> run(AppDatabase db, String text, {DateTime? now}) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw BackupException('That isn’t a backup (it isn’t valid JSON).');
    }
    if (json is! Map || json['p'] is! Map || json['m'] is! Map) {
      throw BackupException('That isn’t a backup from the old EveryDay Mo.');
    }
    // Type promotion doesn't reach into closures, so take the maps out first.
    final (pp, mm) = (json['p'] as Map, json['m'] as Map);
    return db.transaction(() => _Importer(db, pp, mm, now ?? DateTime.now()).run());
  }
}

/// Old amounts are naira with up to 2 decimals; here they're whole kobo.
int _kobo(Object? v) => ((v is num ? v : num.tryParse('$v') ?? 0) * 100).round();

/// Old dates are "YYYY-MM-DD".
DateTime? _date(Object? v) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch('${v ?? ''}');
  return m == null ? null : DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

String _name(Object? v, String fallback) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? fallback : (s.length > 60 ? s.substring(0, 60) : s);
}

/// Optional text: null when missing or blank.
String? _text(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

/// Well before any real entry: the opening balance applies to everything.
final _longAgo = DateTime(2000);

class _Importer {
  _Importer(this.db, this.p, this.m, this.now);
  final AppDatabase db;
  final Map p, m;
  final DateTime now;
  final report = LegacyReport();

  List<Map> _list(Object? v) => [for (final x in (v as List? ?? const [])) if (x is Map) x];

  // Account ids are created on first use, so only needed ones appear.
  final _made = <String>{};
  var _colour = 0;
  static const _colours = [0xFF7C3AED, 0xFF0E9F78, 0xFF0284C7, 0xFFDB2777, 0xFFEA580C, 0xFFCA8A04, 0xFF475569];

  Future<String> _account(String id, String name, AccountKind kind,
      {int opening = 0, DateTime? openingAt, String? institution, String? investmentType}) async {
    if (_made.add(id)) {
      // insertReturningOrNull gives null when "or ignore" skipped the row
      // (it already exists), which is how a re-import counts nothing.
      final inserted = await db.into(db.accounts).insertReturningOrNull(
            AccountsCompanion.insert(
              id: Value(id),
              name: name,
              kind: kind,
              institution: Value(institution),
              investmentType: Value(investmentType),
              openingBalance: Value(opening),
              openingAt: openingAt ?? _longAgo,
              colorValue: _colours[_colour++ % _colours.length],
              sortOrder: Value(100 + _made.length),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      if (inserted != null) report.accounts++;
    }
    return id;
  }

  late final bool _hadAccounts = _list(p['accts']).isNotEmpty;

  /// Where entries without an account go. With no old accounts at all, it
  /// carries the old "starting balance" from Settings.
  Future<String> _main() => _hadAccounts
      ? _account('legacy:acct:main', 'Unassigned (imported)', AccountKind.cash)
      : _account('legacy:acct:main', 'Main (imported)', AccountKind.bank,
          opening: _kobo(p['openCash']), openingAt: _date(p['openDate']) ?? _longAgo);

  Future<String> _outside() => _account('legacy:acct:outside', 'Outside accounts (imported)', AccountKind.wallet);

  static const _kinds = {
    'Salary / bank account': AccountKind.bank,
    'Savings account': AccountKind.savings,
    'Fintech wallet': AccountKind.wallet,
    'Savings app': AccountKind.savings,
    'Investment app': AccountKind.investment,
    'Cash': AccountKind.cash,
    'Domiciliary (USD)': AccountKind.bank,
  };

  // ---- categories ----
  late final Map<String, String> _cats;

  Future<void> _loadCategories() async {
    _cats = {for (final c in await db.select(db.categories).get()) '${c.kind.name}:${c.name}': c.id};
  }

  Future<String> _category(CategoryKind kind, String name) async {
    final key = '${kind.name}:$name';
    final found = _cats[key];
    if (found != null) return found;
    final id = 'legacy:cat:$key';
    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: Value(id),
            name: name,
            kind: kind,
            iconKey: kind == CategoryKind.income ? 'other_in' : 'misc',
            colorValue: 0xFF78716C,
            sortOrder: const Value(500),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    return _cats[key] = id;
  }

  // ---- entries ----
  Future<void> _entry({
    required String id,
    required EntryKind kind,
    required int amount,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    required DateTime at,
    String note = '',
  }) async {
    if (amount <= 0) {
      report.skipped++;
      return;
    }
    final n = await db.into(db.entries).insertReturningOrNull(
          EntriesCompanion.insert(
            id: Value(id),
            kind: kind,
            amount: amount,
            accountId: accountId,
            toAccountId: Value(toAccountId),
            categoryId: Value(categoryId),
            // Old entries have a date only; noon keeps them clear of a cycle
            // that starts at midnight that day.
            occurredAt: at.add(const Duration(hours: 12)),
            note: Value(note.length > 120 ? note.substring(0, 120) : note),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    if (n != null) report.entries++;
  }

  Future<LegacyReport> run() async {
    await _loadCategories();

    // Accounts. The old app counted entries dated *after* the "balance as
    // of" day, so the opening moment is the start of the next day.
    final accts = <String, String>{};
    for (final a in _list(p['accts'])) {
      final asOf = _date(a['asOf']);
      final bank = '${a['bank'] ?? ''}'.trim();
      final name = _name(a['name'], 'Account');
      accts['${a['id']}'] = await _account('legacy:acct:${a['id']}', name, _kinds[a['kind']] ?? AccountKind.bank,
          opening: _kobo(a['open']),
          openingAt: asOf == null ? _longAgo : asOf.add(const Duration(days: 1)),
          institution: bank.isEmpty || bank == name ? null : bank);
    }

    // Goals and holdings become savings / investment accounts. A holding's
    // gain or loss is folded into its opening balance, so its balance ends
    // at the value last typed in the old app without a fake "income".
    final goals = <String, String>{};
    for (final g in _list(p['goals'])) {
      goals['${g['id']}'] = await _account('legacy:goal:${g['id']}', _name('Savings: ${g['name']}', 'Savings'),
          AccountKind.savings, opening: _kobo(g['start']));
    }
    final holdingCost = <String, int>{};
    for (final txs in m.values) {
      for (final t in _list(txs)) {
        if (t['t'] == 'inv' && t['h'] != null) holdingCost['${t['h']}'] = (holdingCost['${t['h']}'] ?? 0) + _kobo(t['a']);
      }
    }
    final holdings = <String, String>{};
    for (final h in _list(p['inv'])) {
      final cost = _kobo(h['start']) + (holdingCost['${h['id']}'] ?? 0);
      final value = h['value'] == null ? cost : _kobo(h['value']);
      holdings['${h['id']}'] = await _account('legacy:hold:${h['id']}', _name(h['name'], 'Investment'),
          AccountKind.investment, opening: _kobo(h['start']) + (value - cost),
          institution: _text(h['platform']), investmentType: _text(h['kind']));
    }

    // Debts: what's still owed is a negative balance; repayments are
    // transfers into the debt account.
    final debts = <String, String>{};
    for (final d in _list(p['debts'])) {
      final owed = _kobo(d['amount']) + _kobo(d['extra']) - _kobo(d['paid0']);
      debts['${d['id']}'] = await _account('legacy:debt:${d['id']}', _name(d['name'], 'Debt'), AccountKind.debt,
          opening: -owed, institution: d['lender'] as String?);
    }

    // Entries.
    final outs = <(String id, String acct, DateTime at, int amount, String note)>[];
    final ins = <(String id, String acct, DateTime at, int amount, String note)>[];
    for (final txs in m.values) {
      for (final t in _list(txs)) {
        final at = _date(t['d']);
        final amount = _kobo(t['a']);
        if (at == null || amount <= 0) {
          report.skipped++;
          continue;
        }
        final id = 'legacy:tx:${t['id']}';
        final acct = accts['${t['acc']}'] ?? await _main();
        final note = '${t['n'] ?? ''}';
        final c = '${t['c'] ?? ''}';
        switch (t['t']) {
          case 'in' when c == 'Transfer in':
            ins.add((id, acct, at, amount, note));
          case 'in':
            await _entry(id: id, kind: EntryKind.income, amount: amount, accountId: acct, at: at, note: note,
                categoryId: await _category(CategoryKind.income, _name(c, 'Other income')));
          case 'out' when t['db'] != null && debts.containsKey('${t['db']}'):
            await _entry(id: id, kind: EntryKind.transfer, amount: amount, accountId: acct,
                toAccountId: debts['${t['db']}'], at: at, note: note);
          case 'out' when c == 'Transfer out':
            outs.add((id, acct, at, amount, note));
          case 'out':
            await _entry(id: id, kind: EntryKind.expense, amount: amount, accountId: acct, at: at, note: note,
                categoryId: await _category(CategoryKind.expense, _name(c, 'Miscellaneous')));
          case 'save':
            final to = goals['${t['g']}'] ??
                await _account('legacy:acct:savings', 'Savings (imported)', AccountKind.savings);
            await _entry(id: id, kind: EntryKind.transfer, amount: amount, accountId: acct, toAccountId: to, at: at, note: note);
          case 'inv':
            final to = holdings['${t['h']}'] ??
                await _account('legacy:acct:invest', 'Investments (imported)', AccountKind.investment);
            await _entry(id: id, kind: EntryKind.transfer, amount: amount, accountId: acct, toAccountId: to, at: at, note: note);
          default:
            report.skipped++;
        }
      }
    }

    // "Transfer out" + "Transfer in" on the same day for the same amount
    // between two different accounts was one move: join them. Anything left
    // went to or came from somewhere this app doesn't track.
    final unmatchedIns = [...ins];
    for (final o in outs) {
      final i = unmatchedIns.indexWhere((x) => x.$3 == o.$3 && x.$4 == o.$4 && x.$2 != o.$2);
      if (i >= 0) {
        final inn = unmatchedIns.removeAt(i);
        await _entry(id: o.$1, kind: EntryKind.transfer, amount: o.$4, accountId: o.$2, toAccountId: inn.$2, at: o.$3,
            note: o.$5.isNotEmpty ? o.$5 : inn.$5);
        report.transfersPaired++;
      } else {
        await _entry(id: o.$1, kind: EntryKind.transfer, amount: o.$4, accountId: o.$2, toAccountId: await _outside(),
            at: o.$3, note: o.$5);
        report.transfersToOutside++;
      }
    }
    for (final i in unmatchedIns) {
      await _entry(id: i.$1, kind: EntryKind.transfer, amount: i.$4, accountId: await _outside(), toAccountId: i.$2,
          at: i.$3, note: i.$5);
      report.transfersToOutside++;
    }

    // IOUs: lending moves money from your main account to a "Loan · owed to
    // you" account; borrowing moves it from a "Debt" account to you.
    for (final i in _list(p['ious'])) {
      final at = _date(i['date']);
      if (at == null) {
        report.skipped++;
        continue;
      }
      final lent = i['dir'] == 'lent';
      final who = _name(i['who'], 'Someone');
      final other = await _account('legacy:iou:${i['id']}', _name('${lent ? 'Lent' : 'Borrowed'}: $who', who),
          lent ? AccountKind.lent : AccountKind.debt);
      final main = await _main();
      final note = '${i['note'] ?? ''}';
      await _entry(id: 'legacy:iou:${i['id']}:0', kind: EntryKind.transfer, amount: _kobo(i['amount']),
          accountId: lent ? main : other, toAccountId: lent ? other : main, at: at, note: note);
      for (final (k, pay) in _list(i['pays']).indexed) {
        final pd = _date(pay['d']);
        if (pd == null) continue;
        await _entry(id: 'legacy:iou:${i['id']}:pay:$k', kind: EntryKind.transfer, amount: _kobo(pay['a']),
            accountId: lent ? other : main, toAccountId: lent ? main : other, at: pd, note: 'Paid back');
      }
    }

    final lastCycle = await _cycles();
    await _budgets(lastCycle);

    final cur = '${p['cur'] ?? ''}';
    if (RegExp(r'^[A-Z]{3}$').hasMatch(cur)) {
      await db.into(db.prefs).insertOnConflictUpdate(PrefsCompanion.insert(key: 'currency', value: cur));
    }
    return report;
  }

  /// Old cycles become real cycles: either the ones started by hand, or one
  /// per month from payday if the old app used "track from my payday".
  /// Returns the id of the newest imported cycle.
  Future<String?> _cycles() async {
    final mode = (p['cycle'] as Map?)?['mode'];
    if (mode != 'manual' && mode != 'payday') return null;
    // Don't mix two timelines: skip if the app already has cycles of its own
    // (cycles from an earlier import of this backup are fine to meet again).
    if ((await db.select(db.cycles).get()).any((c) => c.deletedAt == null && !c.id.startsWith('legacy:'))) {
      report.cyclesSkipped = true;
      return null;
    }

    final starts = <(String id, DateTime start, DateTime? endInclusive)>[];
    if (mode == 'manual') {
      for (final c in _list(p['cycles'])) {
        final s = _date(c['start']);
        if (s != null) starts.add(('legacy:cycle:${c['id']}', s, _date(c['end'])));
      }
    } else {
      final day = ((p['cycle'] as Map)['day'] as num? ?? 25).toInt().clamp(1, 31);
      DateTime payday(int y, int mo) => DateTime(y, mo, day.clamp(1, DateTime(y, mo + 1, 0).day));
      final dates = [
        for (final txs in m.values)
          for (final t in _list(txs)) ?_date(t['d']),
      ]..sort();
      final from = dates.firstOrNull ?? now;
      var s = payday(from.year, from.month);
      if (s.isAfter(from)) s = payday(from.year, from.month - 1);
      for (var guard = 0; !s.isAfter(now) && guard < 600; guard++) {
        starts.add(('legacy:payday:${s.year}-${s.month}', s, null));
        final next = addMonths(s, 1);
        s = payday(next.year, next.month);
      }
    }
    starts.sort((a, b) => a.$2.compareTo(b.$2));

    for (final (i, (id, start, endInclusive)) in starts.indexed) {
      final next = i + 1 < starts.length ? starts[i + 1].$2 : null;
      // An old end date was the last day included; here a cycle ends at the
      // moment after it. Never past the next cycle's start.
      var end = endInclusive?.add(const Duration(days: 1)) ?? next;
      if (end != null && next != null && end.isAfter(next)) end = next;
      final n = await db.into(db.cycles).insertReturningOrNull(
            CyclesCompanion.insert(id: Value(id), startAt: start, endAt: Value(end)),
            mode: InsertMode.insertOrIgnore,
          );
      if (n != null) report.cycles++;
    }
    final last = starts.lastOrNull;
    return last?.$1;
  }

  /// The old app had one standing limit per category. Here limits belong to
  /// a period, so they're set for the period you're in now.
  Future<void> _budgets(String? lastCycleId) async {
    final limits = p['budgets'] as Map? ?? const {};
    if (limits.isEmpty) return;
    final cycles = (await db.select(db.cycles).get()).where((c) => c.deletedAt == null).toList()
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
    final String key;
    if (lastCycleId != null) {
      key = 'cycle:$lastCycleId';
    } else if (cycles.isNotEmpty && cycles.last.endAt == null) {
      key = 'cycle:${cycles.last.id}';
    } else if (cycles.isEmpty) {
      key = 'month:${now.year}-${now.month.toString().padLeft(2, '0')}';
    } else {
      return; // between cycles: nowhere sensible to put them
    }
    for (final MapEntry(key: cat, value: limit) in limits.entries) {
      final name = '$cat';
      if (name == 'Debt repayment') continue; // repayments are transfers now
      final catId = await _category(CategoryKind.expense, _name(name, 'Miscellaneous'));
      final n = await db.into(db.budgets).insertReturningOrNull(
            BudgetsCompanion.insert(
                id: Value('legacy:budget:$key:$catId'), categoryId: catId, periodKey: key, limitAmount: _kobo(limit)),
            mode: InsertMode.insertOrIgnore,
          );
      if (n != null) report.budgets++;
    }
  }
}
