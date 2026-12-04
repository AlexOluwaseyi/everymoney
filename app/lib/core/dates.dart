import 'package:intl/intl.dart';

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month);

/// Dart normalises month 13 to January of the next year, so this is safe
/// across year ends.
DateTime addMonths(DateTime d, int n) => DateTime(d.year, d.month + n);

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

final _monthYear = DateFormat('MMMM y');
final _dayHeader = DateFormat('MMM d, EEEE');
final _dayHeaderYear = DateFormat('MMM d, y, EEEE');
final _date = DateFormat('MMM d, y');
final _time = DateFormat.jm();

String fmtMonth(DateTime d) => _monthYear.format(d);
String fmtDate(DateTime d) => _date.format(d);
String fmtTime(DateTime d) => _time.format(d);

/// "Oct 18, Sunday"; adds the year when it isn't this year.
String fmtDayHeader(DateTime d, {DateTime? now}) =>
    (d.year == (now ?? DateTime.now()).year ? _dayHeader : _dayHeaderYear).format(d);
