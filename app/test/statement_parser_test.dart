import 'package:everyday_mo/data/import/statement_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('dates', () {
    final d = StatementParser.parseDate;
    test('Nigerian day-first and other common formats', () {
      expect(d('01/12/2026'), DateTime(2026, 12, 1));
      expect(d('01-12-26'), DateTime(2026, 12, 1));
      expect(d('2026-12-01'), DateTime(2026, 12, 1));
      expect(d('5 Dec 2026'), DateTime(2026, 12, 5));
      expect(d('05-DEC-26'), DateTime(2026, 12, 5));
      expect(d('Date: 13 November, 2026 10:22'), DateTime(2026, 11, 13));
      expect(d('46358'), DateTime(2026, 12, 2)); // Excel day number
    });
    test('impossible dates are refused', () {
      expect(d('31/04/2026'), isNull);
      expect(d('hello'), isNull);
    });
  });

  group('alerts', () {
    final today = DateTime(2026, 12, 4);

    test('a GTBank-style debit alert', () {
      final rows = StatementParser.parseAlerts('''
Acct:**1234
Amt:NGN5,000.00 DR
Desc:POS/SHOPRITE LEKKI
Date:01-12-2026
Bal:NGN245,300.50''', today: today);
      final r = rows.single;
      expect((r.date, r.amount, r.isIncome), (DateTime(2026, 12, 1), 500000, false));
      expect(r.description, 'POS/SHOPRITE LEKKI');
      expect(r.categoryName, 'Food & groceries');
    });

    test('several alerts at once, credit and debit, balance not mistaken for amount', () {
      final rows = StatementParser.parseAlerts('''
Credit Alert
Acct: 0123***890
Bal: NGN 900,000.00
Amt: NGN 650,000.00 CR
Desc: SALARY NOV 8THGEAR
Date: 25/11/2026

Debit Alert
Amount: N2,500.00
Narration: NETFLIX.COM
Date: 26/11/2026''', today: today);
      expect(rows, hasLength(2));
      expect((rows[0].amount, rows[0].isIncome, rows[0].categoryName), (65000000, true, 'Salary'));
      expect((rows[1].amount, rows[1].isIncome, rows[1].categoryName), (250000, false, 'Utilities, airtime & data'));
    });

    test('an alert without a date uses today; junk is ignored', () {
      final rows = StatementParser.parseAlerts('Amt:NGN1,200.00 DR Desc: BOLT RIDE\n\nhello there', today: today);
      expect(rows.single.date, today);
      expect(rows.single.categoryName, 'Transport & fuel');
    });
  });

  group('CSV', () {
    test('separate debit and credit columns, quoted commas, header below a title', () {
      final rows = StatementParser.parseCsv('''
"Statement of account",,,
Trans Date,Narration,Debit,Credit,Balance
01/11/2026,"POS PURCHASE, SPAR IKEJA","3,500.00",,96500.00
02/11/2026,TRF FROM ADA,,"10,000.00",106500.00
03/11/2026,PIGGYVEST TARGET SAVE,"20,000.00",,86500.00
not a date,total,,,''');
      expect(rows, hasLength(3));
      expect((rows[0].amount, rows[0].isIncome, rows[0].description), (350000, false, 'POS PURCHASE, SPAR IKEJA'));
      expect((rows[1].isIncome, rows[1].categoryName), (true, 'Other income'));
      expect(rows[2].hint, RowHint.savings);
    });

    test('one signed amount column', () {
      final rows = StatementParser.parseCsv('Date;Description;Amount\n2026-11-05;Rent;-150000\n2026-11-06;Refund;2500.5');
      expect([for (final r in rows) (r.amount, r.isIncome)], [(15000000, false), (250050, true)]);
      expect(rows[1].categoryName, 'Refunds');
    });

    test('no recognisable header: nothing', () {
      expect(StatementParser.parseCsv('a,b,c\n1,2,3'), isEmpty);
    });
  });

  test('category guesses flag savings, investments and loan repayments', () {
    expect(StatementParser.guess('COWRYWISE DEBIT', isIncome: false).$2, RowHint.savings);
    expect(StatementParser.guess('BAMBOO INVEST', isIncome: false).$2, RowHint.investment);
    expect(StatementParser.guess('FAIRMONEY LOAN REPAYMENT', isIncome: false).$2, RowHint.loanRepayment);
    expect(StatementParser.guess('IKEDC PREPAID', isIncome: false).$1, 'Utilities, airtime & data');
    expect(StatementParser.guess('WHATEVER', isIncome: false).$1, 'Miscellaneous');
  });
}
