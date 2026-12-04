import 'dart:math';

import 'db/app_database.dart';

/// How a savings goal is going.
class GoalProgress {
  const GoalProgress({
    required this.saved,
    required this.target,
    this.due,
    this.perPeriod,
    this.periodsLeft,
    this.overdue = false,
  });

  final int saved;
  final int target;
  final DateTime? due;

  /// Roughly how much to put in each cycle (or month) to reach [target] by
  /// [due]. Null without a date, or once reached.
  final int? perPeriod;
  final int? periodsLeft;

  /// The date has passed and the target wasn't reached.
  final bool overdue;

  int get remaining => max(0, target - saved);
  bool get reached => saved >= target;
  double get share => target <= 0 ? 1 : (saved / target).clamp(0.0, 1.0);
}

/// Average length of finished cycles (the last three), in days, or a month
/// (30.44 days) when there are none, which is what the old app assumed.
double averagePeriodDays(List<Cycle> cycles) {
  final done = [
    for (final c in cycles)
      if (c.endAt != null) c.endAt!.difference(c.startAt).inHours / 24,
  ];
  if (done.isEmpty) return 30.44;
  final last = done.sublist(max(0, done.length - 3));
  return last.reduce((a, b) => a + b) / last.length;
}

/// Progress for an account with a goal. [periodDays] is how long a cycle
/// (or month) usually lasts, for "save about ₦X per cycle".
GoalProgress goalProgress(Account a, int balance, {required DateTime now, double periodDays = 30.44}) {
  final target = a.goalTarget ?? 0;
  final due = a.goalDueAt;
  if (balance >= target || due == null) return GoalProgress(saved: balance, target: target, due: due);
  if (!due.isAfter(now)) return GoalProgress(saved: balance, target: target, due: due, overdue: true);
  final days = due.difference(now).inHours / 24;
  // At least one period: with days to go, the whole amount is due "this cycle".
  final periods = max(1, (days / periodDays).floor());
  final remaining = target - balance;
  return GoalProgress(
    saved: balance,
    target: target,
    due: due,
    periodsLeft: periods,
    // Advice, not accounting: round up to the next ₦100 (10,000 kobo).
    perPeriod: ((remaining / periods) / 10000).ceil() * 10000,
  );
}
