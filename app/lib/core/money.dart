import 'package:intl/intl.dart';

/// Money is stored as whole kobo (an `int`), never as a `double`.
/// Doubles cannot represent most decimals exactly (0.1 + 0.2 != 0.3), and
/// those tiny errors add up across thousands of entries. Integers don't drift.
abstract final class Money {
  static const _symbols = {
    'NGN': '₦', 'USD': r'$', 'GBP': '£', 'EUR': '€',
    'GHS': 'GH₵', 'KES': 'KSh', 'ZAR': 'R', 'CAD': r'CA$',
  };

  /// 1310000 → "₦13,100.00". With [signed], positives get a "+".
  /// Negatives use a real minus sign (−), which reads better than a hyphen.
  static String format(int minor, {String currency = 'NGN', bool signed = false}) {
    final f = NumberFormat.currency(
      locale: 'en',
      symbol: _symbols[currency] ?? '$currency ',
      decimalDigits: 2,
    );
    final body = f.format(minor.abs() / 100);
    if (minor < 0) return '−$body';
    if (signed && minor > 0) return '+$body';
    return body;
  }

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
