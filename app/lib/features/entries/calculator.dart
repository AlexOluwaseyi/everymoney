import '../../core/money.dart';

/// The amount keypad's brain. Plain Dart, no Flutter, so it is easy to test.
///
/// The expression is kept as text ("1500+200×3"). Numbers are converted to
/// kobo before any maths, so results are exact: × and ÷ round to the nearest
/// kobo once, at the end of each step.
class Calculator {
  Calculator([String initial = '']) : _expr = initial;

  String _expr;
  String get expression => _expr;

  static const ops = ['+', '−', '×', '÷'];
  static bool _isOp(String c) => ops.contains(c);

  bool get isEmpty => _expr.isEmpty;
  bool get hasOperator => _expr.split('').skip(1).any(_isOp);

  /// The number currently being typed (after the last operator).
  String get _current {
    final i = _expr.split('').lastIndexWhere(_isOp);
    return _expr.substring(i + 1);
  }

  void digit(String d) {
    assert(RegExp(r'^\d$').hasMatch(d));
    final cur = _current;
    if (cur.contains('.') && cur.split('.').last.length >= 2) return; // kobo only
    if (cur == '0') _expr = _expr.substring(0, _expr.length - 1); // no "007"
    if (cur.replaceAll('.', '').length >= 12) return; // ₦ billions is enough
    _expr += d;
  }

  void dot() {
    final cur = _current;
    if (cur.contains('.')) return;
    _expr += cur.isEmpty ? '0.' : '.';
  }

  void op(String o) {
    assert(_isOp(o));
    if (_expr.isEmpty) return;
    final last = _expr[_expr.length - 1];
    if (_isOp(last) || last == '.') {
      _expr = _expr.substring(0, _expr.length - 1); // replace, don't stack
    }
    _expr += o;
  }

  void backspace() {
    if (_expr.isNotEmpty) _expr = _expr.substring(0, _expr.length - 1);
  }

  void clear() => _expr = '';

  /// Replaces the expression with its result. Returns false, leaving the
  /// expression alone, if it can't be worked out (divide by zero) or comes
  /// out negative: entry amounts are always positive.
  bool equals() {
    final v = evaluate();
    if (v == null || v < 0) return false;
    _expr = v == 0 ? '' : _plain(v);
    return true;
  }

  /// The value in kobo, or null if the expression is invalid.
  /// × and ÷ are done before + and −, like on paper.
  int? evaluate() {
    var s = _expr;
    if (s.isEmpty) return 0;
    if (_isOp(s[s.length - 1])) s = s.substring(0, s.length - 1); // "50+" → 50

    final nums = <int>[];
    final opsFound = <String>[];
    var buf = '';
    for (final c in s.split('')) {
      if (_isOp(c)) {
        final n = Money.parse(buf);
        if (n == null) return null;
        nums.add(n);
        opsFound.add(c);
        buf = '';
      } else {
        buf += c;
      }
    }
    final last = Money.parse(buf);
    if (last == null) return null;
    nums.add(last);

    // First pass: × and ÷. Both sides are in kobo, so divide/multiply by 100
    // to keep the result in kobo. `~/` is integer division; adding half the
    // divisor first makes it round to nearest instead of always down.
    final sums = [nums.first];
    final addOps = <String>[];
    for (var i = 0; i < opsFound.length; i++) {
      final o = opsFound[i], b = nums[i + 1];
      if (o == '×') {
        sums.last = _roundDiv(sums.last * b, 100);
      } else if (o == '÷') {
        if (b == 0) return null;
        sums.last = _roundDiv(sums.last * 100, b);
      } else {
        sums.add(b);
        addOps.add(o);
      }
    }
    // Second pass: + and −, left to right.
    var total = sums.first;
    for (var i = 0; i < addOps.length; i++) {
      total = addOps[i] == '+' ? total + sums[i + 1] : total - sums[i + 1];
    }
    return total;
  }

  static int _roundDiv(int a, int b) {
    final neg = (a < 0) != (b < 0);
    final q = (a.abs() + b.abs() ~/ 2) ~/ b.abs();
    return neg ? -q : q;
  }

  /// Kobo → "1500" or "1500.5" (no symbol or commas, so it can be edited).
  static String _plain(int kobo) {
    assert(kobo >= 0);
    final whole = kobo ~/ 100, frac = kobo % 100;
    if (frac == 0) return '$whole';
    final f = frac.toString().padLeft(2, '0');
    return '$whole.${f.endsWith('0') ? f[0] : f}';
  }

  /// Starts the keypad from an existing amount (editing an entry).
  factory Calculator.fromKobo(int kobo) => Calculator(kobo == 0 ? '' : _plain(kobo));

  /// The expression with thousands separators, for display: "1,500+200×3".
  String get pretty {
    if (_expr.isEmpty) return '0';
    return _expr.replaceAllMapped(RegExp(r'\d+'), (m) {
      // Only group the whole-number part, not digits after a dot.
      final start = m.start;
      if (start > 0 && _expr[start - 1] == '.') return m[0]!;
      return m[0]!.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
    });
  }
}
