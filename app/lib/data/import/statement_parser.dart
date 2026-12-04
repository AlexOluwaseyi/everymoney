import '../../core/money.dart';

/// Why a row might not be ordinary income or spending.
enum RowHint {
  none,

  /// Money to a savings app: better recorded as a transfer to that account.
  savings,

  /// Money to an investment platform: likewise a transfer.
  investment,

  /// A loan repayment: a transfer into the debt account.
  loanRepayment,
}

/// One transaction read from alerts or a statement, before it's saved.
class ParsedRow {
  ParsedRow({
    required this.date,
    required this.amount,
    required this.isIncome,
    required this.description,
    required this.categoryName,
    this.hint = RowHint.none,
  });

  final DateTime date;

  /// Kobo, always positive.
  final int amount;
  bool isIncome;
  final String description;
  String categoryName;
  final RowHint hint;
}

/// Reads bank alerts (SMS or email) and CSV statements into [ParsedRow]s,
/// and guesses a category from the description. Ported from the original
/// EveryDay Mo, which was tuned on Nigerian banks and fintechs.
abstract final class StatementParser {
  // ---- categories ----

  static final _rules = <(RegExp, String, RowHint)>[
    (RegExp(r'salary|payroll|sal\b', caseSensitive: false), 'Salary', RowHint.none),
    (RegExp(r'uber|bolt|taxify|indrive|fuel|petrol|filling|lag ride|brt|cowry card', caseSensitive: false),
        'Transport & fuel', RowHint.none),
    (RegExp(r'shoprite|spar|market|grocer|chicken republic|kfc|domino|restaurant|eatery|food|chowdeck|glovo',
        caseSensitive: false), 'Food & groceries', RowHint.none),
    (RegExp(r'mtn|airtel|glo\b|9mobile|airtime|data|dstv|gotv|startimes|ikedc|ekedc|aedc|phed|electric|nepa|showmax|netflix|spotify',
        caseSensitive: false), 'Utilities, airtime & data', RowHint.none),
    (RegExp(r'rent|landlord|estate|caution fee', caseSensitive: false), 'Rent & housing', RowHint.none),
    (RegExp(r'sms charge|maintenance fee|stamp duty|vat|commission|charge|levy', caseSensitive: false), 'Bank charges',
        RowHint.none),
    (RegExp(r'hospital|pharm|clinic|hmo|lab\b', caseSensitive: false), 'Health', RowHint.none),
    (RegExp(r'school|tuition|fees|waec|jamb', caseSensitive: false), 'Education', RowHint.none),
    (RegExp(r'tithe|offering|church|mosque|zakat|donation', caseSensitive: false), 'Tithe & charity', RowHint.none),
    (RegExp(r'loan|repayment|carbon|fairmoney|branch|renmoney|palmcredit', caseSensitive: false), 'Miscellaneous',
        RowHint.loanRepayment),
    (RegExp(r'piggyvest|cowrywise|kuda save|target save|savings', caseSensitive: false), 'Miscellaneous',
        RowHint.savings),
    (RegExp(r'bamboo|risevest|trove|chaka|stanbic ibtc asset|meristem|investment|t-?bill|mutual fund|crypto|binance',
        caseSensitive: false), 'Miscellaneous', RowHint.investment),
    (RegExp(r'jumia|konga|aliexpress|amazon|boutique|mall', caseSensitive: false), 'Shopping & clothing', RowHint.none),
    (RegExp(r'cinema|filmhouse|bet9ja|sportybet|\bbet\b|lounge|club', caseSensitive: false), 'Entertainment',
        RowHint.none),
  ];

  /// A category name (one of the app's starter categories) and a hint.
  static (String, RowHint) guess(String desc, {required bool isIncome}) {
    if (isIncome) {
      if (RegExp(r'salary|payroll|sal\b', caseSensitive: false).hasMatch(desc)) return ('Salary', RowHint.none);
      if (RegExp(r'reversal|refund', caseSensitive: false).hasMatch(desc)) return ('Refunds', RowHint.none);
      return ('Other income', RowHint.none);
    }
    for (final (re, cat, hint) in _rules) {
      if (cat == 'Salary') continue;
      if (re.hasMatch(desc)) return (cat, hint);
    }
    return ('Miscellaneous', RowHint.none);
  }

  // ---- dates ----

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  static int _year(String y) => y.length == 2 ? 2000 + int.parse(y) : int.parse(y);

  static DateTime? _valid(int y, int m, int d) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final t = DateTime(y, m, d);
    return t.month == m ? t : null; // rejects 31 April
  }

  /// Reads the date formats Nigerian banks use. Day comes before month
  /// ("01/12/2026" is 1 December), as on Nigerian statements.
  static DateTime? parseDate(String? input) {
    if (input == null) return null;
    final s = input.trim();
    RegExpMatch? m;
    if ((m = RegExp(r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(s)) != null) {
      return _valid(int.parse(m![1]!), int.parse(m[2]!), int.parse(m[3]!));
    }
    if ((m = RegExp(r'(\d{1,2})[-/. ]([A-Za-z]{3})[A-Za-z]*[-/. ,]*(\d{2,4})').firstMatch(s)) != null) {
      final mo = _months[m![2]!.toLowerCase()];
      if (mo != null) return _valid(_year(m[3]!), mo, int.parse(m[1]!));
    }
    if ((m = RegExp(r'(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})').firstMatch(s)) != null) {
      return _valid(_year(m![3]!), int.parse(m[2]!), int.parse(m[1]!));
    }
    // Excel exports sometimes keep dates as day serials (days since 1899-12-30).
    if (RegExp(r'^\d{5}(\.\d+)?$').hasMatch(s)) {
      final d = DateTime.utc(1899, 12, 30).add(Duration(days: double.parse(s).floor()));
      return DateTime(d.year, d.month, d.day);
    }
    return null;
  }

  // ---- alerts ----

  static ParsedRow _row(DateTime date, int amount, bool isIncome, String desc) {
    final (cat, hint) = guess(desc, isIncome: isIncome);
    final d = desc.trim();
    return ParsedRow(
      date: date,
      amount: amount,
      isIncome: isIncome,
      description: d.length > 120 ? d.substring(0, 120) : d,
      categoryName: cat,
      hint: hint,
    );
  }

  /// Reads one or many pasted debit/credit alerts. Alerts are split on blank
  /// lines, or where a new "Acct:", "Debit Alert" … begins.
  static List<ParsedRow> parseAlerts(String text, {DateTime? today}) {
    final blocks = text
        .split(RegExp(r'\n\s*\n|(?=\b(?:Acct|Acc(?:oun)?t\s*No|Txn|Debit Alert|Credit Alert)\b[:\s])',
            caseSensitive: false))
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty);
    final out = <ParsedRow>[];
    for (final b in blocks) {
      // Prefer the amount on an "Amt"/"Amount" line, so a balance mentioned
      // first isn't read as the amount.
      final labelled = RegExp(r'(?:amt|amount)[:\s]*(?:NGN|N|₦)?\s?([\d,]+(?:\.\d{1,2})?)', caseSensitive: false)
          .firstMatch(b);
      final any = RegExp(r'(?:NGN|₦|\bN)\s?([\d,]+(?:\.\d{1,2})?)').firstMatch(b);
      final amount = Money.parse((labelled ?? any)?[1] ?? '');
      if (amount == null || amount <= 0) continue;

      final credit = RegExp(r'\b(cr|credit(?:ed)?)\b', caseSensitive: false).hasMatch(b) &&
          !RegExp(r'\b(dr|debit(?:ed)?)\b', caseSensitive: false).hasMatch(b);
      final descM = RegExp(r'(?:desc(?:ription)?|narration|remarks?)[:\s]+(.+?)(?:\n|bal|avail|date|$)',
              caseSensitive: false)
          .firstMatch(b);
      final desc = descM?[1] ?? b.replaceAll(RegExp(r'\s+'), ' ');
      final dateLine = RegExp(r'(?:date|dt)[:\s]+([^\n]+)', caseSensitive: false).firstMatch(b)?[1];
      final date = parseDate(dateLine) ?? parseDate(b) ?? today ?? DateTime.now();
      out.add(_row(DateTime(date.year, date.month, date.day), amount, credit, desc.length > 80 && descM == null ? desc.substring(0, 80) : desc));
    }
    return out;
  }

  // ---- CSV ----

  /// Splits CSV text into rows of cells, handling quotes. Commas, tabs and
  /// semicolons all separate cells, since bank exports use all three.
  static List<List<String>> splitCsv(String text) {
    final rows = <List<String>>[];
    var cur = <String>[''];
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cur[cur.length - 1] += '"';
            i++;
          } else {
            quoted = false;
          }
        } else {
          cur[cur.length - 1] += ch;
        }
      } else if (ch == '"') {
        quoted = true;
      } else if (ch == ',' || ch == '\t' || ch == ';') {
        cur.add('');
      } else if (ch == '\n') {
        rows.add(cur);
        cur = [''];
      } else if (ch != '\r') {
        cur[cur.length - 1] += ch;
      }
    }
    rows.add(cur);
    return rows.where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
  }

  /// Finds the header row (a date column plus debit/credit or amount
  /// columns) in the first 40 rows, then reads every row below it.
  static List<ParsedRow> parseCsv(String text) {
    final rows = splitCsv(text);
    int? header;
    late int dCol, drCol, crCol, amCol, descCol;
    for (var i = 0; i < rows.length && i < 40; i++) {
      final r = rows[i].map((c) => c.toLowerCase().trim()).toList();
      int find(RegExp re) => r.indexWhere(re.hasMatch);
      final d = find(RegExp(r'date'));
      final dr = find(RegExp(r'debit|withdraw|money out|\bdr\b|paid out'));
      final cr = find(RegExp(r'credit|deposit|lodg|money in|\bcr\b|paid in'));
      final am = find(RegExp(r'^amount|amount$'));
      final ds = find(RegExp(r'desc|narrat|remark|details|particular|transaction'));
      if (d >= 0 && (dr >= 0 || cr >= 0 || am >= 0)) {
        header = i;
        (dCol, drCol, crCol, amCol, descCol) = (d, dr, cr, am, ds);
        break;
      }
    }
    if (header == null) return const [];

    String cell(List<String> r, int i) => i >= 0 && i < r.length ? r[i] : '';
    final out = <ParsedRow>[];
    for (final r in rows.skip(header + 1)) {
      final date = parseDate(cell(r, dCol));
      if (date == null) continue;
      final debit = Money.parse(cell(r, drCol)) ?? 0;
      final credit = Money.parse(cell(r, crCol)) ?? 0;
      int amount;
      bool income;
      if (debit > 0) {
        (amount, income) = (debit, false);
      } else if (credit > 0) {
        (amount, income) = (credit, true);
      } else if (amCol >= 0) {
        final v = Money.parse(cell(r, amCol)) ?? 0;
        if (v == 0) continue;
        // One signed amount column: negative is money out, unless the row
        // says "CR".
        amount = v.abs();
        income = v > 0 && (drCol < 0 || RegExp(r'\bcr\b', caseSensitive: false).hasMatch(r.join(' ')));
      } else {
        continue;
      }
      final desc = descCol >= 0 ? cell(r, descCol) : r.join(' ');
      out.add(_row(date, amount, income, desc));
    }
    return out;
  }
}
