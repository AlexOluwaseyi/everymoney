import 'package:everyday_mo/features/entries/calculator.dart';
import 'package:flutter_test/flutter_test.dart';

Calculator typed(String keys) {
  final c = Calculator();
  for (final k in keys.split('')) {
    switch (k) {
      case '.':
        c.dot();
      case '+' || '−' || '×' || '÷':
        c.op(k);
      case '<':
        c.backspace();
      default:
        c.digit(k);
    }
  }
  return c;
}

void main() {
  test('plain amounts', () {
    expect(typed('13100').evaluate(), 1310000);
    expect(typed('2.5').evaluate(), 250);
    expect(typed('').evaluate(), 0);
  });

  test('× and ÷ before + and −', () {
    expect(typed('1500+200×3').evaluate(), 210000);
    expect(typed('100−20÷4').evaluate(), 9500);
  });

  test('money maths is exact and rounds to the kobo', () {
    expect(typed('0.1+0.2').evaluate(), 30); // 0.3 exactly, unlike doubles
    expect(typed('100÷3').evaluate(), 3333); // ₦33.33
    expect(typed('10÷3×3').evaluate(), 999); // rounding happens per step
  });

  test('divide by zero is invalid, not a crash', () {
    expect(typed('5÷0').evaluate(), isNull);
    final c = typed('5÷0');
    expect(c.equals(), isFalse);
    expect(c.expression, '5÷0');
  });

  test('a negative result is refused and the expression kept', () {
    final c = typed('5−10');
    expect(c.evaluate(), -500);
    expect(c.equals(), isFalse);
    expect(c.expression, '5−10');
  });

  test('typing rules', () {
    expect(typed('+5').expression, '5'); // can't start with an operator
    expect(typed('5+×2').expression, '5×2'); // operator replaces operator
    expect(typed('007').expression, '7'); // no leading zeros
    expect(typed('.5').expression, '0.5');
    expect(typed('1.2.3').expression, '1.23'); // one dot per number
    expect(typed('1.239').expression, '1.23'); // two decimals max
    expect(typed('12<3').expression, '13');
    expect(typed('50+').evaluate(), 5000); // trailing operator ignored
  });

  test('equals replaces the expression with the result', () {
    final c = typed('1500+200×3');
    expect(c.equals(), isTrue);
    expect(c.expression, '2100');
    expect(typed('7÷2').let((c) => c..equals()).expression, '3.5');
  });

  test('fromKobo and pretty display', () {
    expect(Calculator.fromKobo(1310050).expression, '13100.5');
    expect(Calculator.fromKobo(0).expression, '');
    expect(typed('1500000+2000.25').pretty, '1,500,000+2,000.25');
    expect(typed('').pretty, '0');
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
