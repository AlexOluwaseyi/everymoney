import 'package:intl/intl.dart';

/// Money is stored as whole kobo (an `int`), never as a `double`.
/// Doubles cannot represent most decimals exactly (0.1 + 0.2 != 0.3), and
/// those tiny errors add up across thousands of entries. Integers don't drift.
abstract final class Money {
  static const _symbols = {
    'NGN': '₦', 'USD': r'$', 'GBP': '£', 'EUR': '€',
    'GHS': 'GH₵', 'KES': 'KSh', 'ZAR': 'R', 'CAD': r'CA$',
  };

  /// Currencies offered in Settings, with names.
  static const currencies = {
    'NGN': 'Nigerian naira', 'USD': 'US dollar', 'GBP': 'British pound', 'EUR': 'Euro',
    'GHS': 'Ghanaian cedi', 'KES': 'Kenyan shilling', 'ZAR': 'South African rand', 'CAD': 'Canadian dollar',
  };

  /// The app's currency, set from Settings when the app starts and whenever
  /// it changes (see main.dart). It only changes the symbol shown: amounts
  /// are never converted.
  static String currency = 'NGN';

  static String get symbol => _symbols[currency] ?? '$currency ';

  /// For text fields: "₦ " before what you type.
  static String get prefix => symbol.endsWith(' ') ? symbol : '$symbol ';

  /// 1310000 → "₦13,100.00". With [signed], positives get a "+".
  /// Negatives use a real minus sign (−), which reads better than a hyphen.
  static String format(int minor, {String? currency, bool signed = false}) {
    final code = currency ?? Money.currency;
    final f = NumberFormat.currency(
      locale: 'en',
      symbol: _symbols[code] ?? '$code ',
      decimalDigits: 2,
    );
    final body = f.format(minor.abs() / 100);
    if (minor < 0) return '−$body';
    if (signed && minor > 0) return '+$body';
    return body;
  }

  /// Compact form for chart axes: 65000000 → "₦650k", 120000000 → "₦1.2M".
  static String short(int minor, {String? currency}) {
    final code = currency ?? Money.currency;
    final sym = _symbols[code] ?? '$code ';
    final v = minor.abs() / 100;
    final String body;
    if (v >= 1e9) {
      body = '${_trim(v / 1e9)}B';
    } else if (v >= 1e6) {
      body = '${_trim(v / 1e6)}M';
    } else if (v >= 1e3) {
      body = '${(v / 1e3).round()}k';
    } else {
      body = v.round().toString();
    }
    return '${minor < 0 ? '−' : ''}$sym$body';
  }

  static String _trim(double x) => x >= 100 ? x.round().toString() : x.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');

  /// Parses what a person types ("13,100.5", "₦2,000") into kobo, without
  /// going through a double. Returns null if it isn't a number.
  static int? parse(String input) {
    final s = input.replaceAll(RegExp(r'[^0-9.\-]'), '');
    final m = RegExp(r'^(-?)(\d*)(?:\.(\d{0,2})\d*)?$').firstMatch(s);
    if (m == null || (m[2]!.isEmpty && (m[3] ?? '').isEmpty)) return null;
    final whole = int.parse(m[2]!.isEmpty ? '0' : m[2]!);
    final frac = int.parse((m[3] ?? '').padRight(2, '0'));
    final v = whole * 100 + frac;
    return m[1] == '-' ? -v : v;
  }
}
