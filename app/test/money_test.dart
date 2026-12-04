import 'package:everyday_mo/core/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money.format', () {
    test('formats kobo as naira with two decimals', () {
      expect(Money.format(1310000), '₦13,100.00');
      expect(Money.format(5), '₦0.05');
    });
    test('negatives use a minus sign; signed adds a plus', () {
      expect(Money.format(-210000), '−₦2,100.00');
      expect(Money.format(15000000, signed: true), '+₦150,000.00');
      expect(Money.format(0, signed: true), '₦0.00');
    });
  });

  test('Money.short for chart axes', () {
    expect(Money.short(65000000), '₦650k');
    expect(Money.short(120000000), '₦1.2M');
    expect(Money.short(200000000), '₦2M');
    expect(Money.short(95000), '₦950');
    expect(Money.short(0), '₦0');
  });

  group('Money.parse', () {
    test('reads typed amounts into kobo without floating point', () {
      expect(Money.parse('13,100'), 1310000);
      expect(Money.parse('₦2,000.5'), 200050);
      expect(Money.parse('0.1'), 10);
      expect(Money.parse('.25'), 25);
      expect(Money.parse('19.999'), 1999); // extra decimals are cut, not rounded
      expect(Money.parse('-50'), -5000);
    });
    test('rejects things that are not numbers', () {
      expect(Money.parse(''), isNull);
      expect(Money.parse('abc'), isNull);
      expect(Money.parse('1.2.3'), isNull);
    });
  });
}
