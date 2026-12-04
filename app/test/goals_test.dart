import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/goals.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 12, 4);

Account goal({int? target, DateTime? due}) => Account(
    id: 'g', name: 'Rent 2027', kind: AccountKind.savings, openingBalance: 0, openingAt: now, colorValue: 0,
    archived: false, countInTotal: true, sortOrder: 0, createdAt: now, updatedAt: now, goalTarget: target, goalDueAt: due);

Cycle cycle(DateTime start, DateTime? end) =>
    Cycle(id: '$start', startAt: start, endAt: end, createdAt: start, updatedAt: start);

void main() {
  test('save per period to reach the target by the date', () {
    final g = goalProgress(goal(target: 180000000, due: DateTime(2027, 6, 4)), 30000000, now: now);
    // 182 days ≈ 5.98 months → 5 whole periods, 1.5M left → 300k each.
    expect((g.periodsLeft, g.perPeriod), (5, 30000000));
    expect(g.share, closeTo(1 / 6, 1e-9));
    expect(g.reached, isFalse);
  });

  test('cycle length comes from recent finished cycles', () {
    final days = averagePeriodDays([
      cycle(DateTime(2026, 8, 25), DateTime(2026, 9, 25)),
      cycle(DateTime(2026, 9, 25), DateTime(2026, 10, 23)), // salary came early
      cycle(DateTime(2026, 10, 23), DateTime(2026, 11, 25)),
      cycle(DateTime(2026, 11, 25), null),
    ]);
    expect(days, closeTo((31 + 28 + 33) / 3, 0.05));
    expect(averagePeriodDays([]), 30.44);
  });

  test('reached, no date, overdue, and less than one period left', () {
    expect(goalProgress(goal(target: 100, due: DateTime(2027)), 150, now: now).reached, isTrue);
    expect(goalProgress(goal(target: 100, due: DateTime(2027)), 150, now: now).share, 1);
    expect(goalProgress(goal(target: 100), 10, now: now).perPeriod, isNull);
    expect(goalProgress(goal(target: 100, due: DateTime(2026, 12, 1)), 10, now: now).overdue, isTrue);
    final soon = goalProgress(goal(target: 100, due: DateTime(2026, 12, 10)), 10, now: now);
    expect((soon.periodsLeft, soon.perPeriod), (1, 10000)); // ₦0.90 left → "about ₦100"
    // ₦1.45M over 6 periods is ₦241,666.67 → "about ₦241,700".
    expect(goalProgress(goal(target: 175000000, due: DateTime(2027, 6, 5)), 30000000, now: now).perPeriod, 24170000);
  });
}
