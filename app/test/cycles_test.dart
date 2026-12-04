import 'package:drift/native.dart';
import 'package:everyday_mo/core/cycles.dart';
import 'package:everyday_mo/data/db/app_database.dart';
import 'package:everyday_mo/data/models.dart';
import 'package:everyday_mo/data/repositories/cycle_repository.dart';
import 'package:everyday_mo/data/repositories/entry_repository.dart';
import 'package:everyday_mo/features/period/period_nav.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late CycleRepository cycles;
  late EntryRepository entries;
  late String accountId, food;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    cycles = CycleRepository(db);
    entries = EntryRepository(db);
    accountId = (await db.into(db.accounts).insertReturning(AccountsCompanion.insert(
            name: 'Access', kind: AccountKind.bank, openingAt: DateTime(2026), colorValue: 0)))
        .id;
    food = (await (db.select(db.categories)..where((c) => c.name.equals('Food & groceries'))).getSingle()).id;
  });
  tearDown(() => db.close());

  Future<String> spend(DateTime at, {String? pin}) => entries.save(EntryDraft(
      kind: EntryKind.expense, amount: 100, accountId: accountId, categoryId: food, occurredAt: at, cycleId: pin));

  Future<List<DateTime>> datesIn(Period p) async =>
      (await entries.watchPeriod(p).first).map((v) => v.entry.occurredAt).toList();

  Future<List<Period>> periods() async =>
      cyclePeriods(await cycles.watchAll().first, earliestEntry: await entries.watchEarliest().first)
          .map((p) => p.period)
          .toList();

  test('starting a cycle closes the current one at the same moment', () async {
    await cycles.startNew(DateTime(2026, 10, 25, 9));
    await cycles.startNew(DateTime(2026, 11, 23, 14, 30));
    final all = await cycles.watchAll().first;
    expect(all, hasLength(2));
    expect(all[0].endAt, DateTime(2026, 11, 23, 14, 30));
    expect(all[1].startAt, DateTime(2026, 11, 23, 14, 30));
    expect(all[1].endAt, isNull);
  });

  test('salary lands mid-day: spending before it stays in the old cycle', () async {
    await cycles.startNew(DateTime(2026, 10, 25, 9));
    await spend(DateTime(2026, 11, 23, 8)); // breakfast from old money
    await spend(DateTime(2026, 11, 23, 18)); // dinner after salary
    // Opened the app two days later and backdated the cycle to salary time.
    await cycles.startNew(DateTime(2026, 11, 23, 12));

    final p = await periods();
    expect(await datesIn(p[0]), [DateTime(2026, 11, 23, 8)]);
    expect(await datesIn(p[1]), [DateTime(2026, 11, 23, 18)]);
  });

  test('a cycle cannot start before the current one, or in the future', () async {
    await cycles.startNew(DateTime(2026, 11, 25, 9));
    expect(() => cycles.startNew(DateTime(2026, 11, 25, 9)), throwsA(isA<CycleException>()));
    expect(() => cycles.startNew(DateTime(2026, 11, 20)), throwsA(isA<CycleException>()));
    expect(() => cycles.startNew(DateTime.now().add(const Duration(days: 2))), throwsA(isA<CycleException>()));
    expect(await cycles.watchAll().first, hasLength(1));
  });

  test('two starts in the same second are rejected, not a zero-length cycle', () async {
    await cycles.startNew(DateTime(2026, 11, 25, 9, 0, 0, 100));
    expect(() => cycles.startNew(DateTime(2026, 11, 25, 9, 0, 0, 900)), throwsA(isA<CycleException>()));
  });

  test('removing the newest cycle reopens the previous one (undo)', () async {
    await cycles.startNew(DateTime(2026, 10, 25));
    final id = await cycles.startNew(DateTime(2026, 11, 25));
    await cycles.remove(id);
    final all = await cycles.watchAll().first;
    expect(all.single.endAt, isNull);
  });

  test('removing a middle cycle merges it into the one before', () async {
    await cycles.startNew(DateTime(2026, 9, 25));
    final mid = await cycles.startNew(DateTime(2026, 10, 25));
    await cycles.startNew(DateTime(2026, 11, 25));
    await cycles.remove(mid);
    final all = await cycles.watchAll().first;
    expect(all, hasLength(2));
    expect(all[0].endAt, DateTime(2026, 11, 25));
  });

  test('moving a start moves the previous end, within limits', () async {
    await cycles.startNew(DateTime(2026, 10, 25));
    final id = await cycles.startNew(DateTime(2026, 11, 25));
    await cycles.moveStart(id, DateTime(2026, 11, 23, 10));
    var all = await cycles.watchAll().first;
    expect(all[0].endAt, DateTime(2026, 11, 23, 10));
    expect(all[1].startAt, DateTime(2026, 11, 23, 10));

    expect(() => cycles.moveStart(id, DateTime(2026, 10, 1)), throwsA(isA<CycleException>()));
    all = await cycles.watchAll().first;
    expect(() => cycles.moveStart(all[0].id, DateTime(2026, 11, 24)), throwsA(isA<CycleException>()));
  });

  test('a pinned entry counts in its cycle, not the one its date falls in', () async {
    final oct = await cycles.startNew(DateTime(2026, 10, 25));
    await cycles.startNew(DateTime(2026, 11, 25));
    await spend(DateTime(2026, 11, 26), pin: oct);

    final p = await periods();
    expect(await datesIn(p[0]), [DateTime(2026, 11, 26)]);
    expect(await datesIn(p[1]), isEmpty);

    // Removing the cycle unpins the entry; it falls back to its date.
    await cycles.remove(oct);
    final after = await periods();
    expect(after, hasLength(1)); // only the Nov cycle; Nov 26 falls inside it
    expect(await datesIn(after.single), [DateTime(2026, 11, 26)]);
  });

  test('"before your first cycle" appears only when older entries exist', () async {
    await cycles.startNew(DateTime(2026, 11, 25));
    expect(await periods(), hasLength(1));
    await spend(DateTime(2026, 11, 2));
    final p = await periods();
    expect(p, hasLength(2));
    expect(p.first.cycleId, isNull);
    expect(await datesIn(p.first), [DateTime(2026, 11, 2)]);
  });

  group('ending a cycle without starting another', () {
    test('leaves a gap whose entries belong to no cycle', () async {
      await cycles.startNew(DateTime(2026, 10, 25));
      await cycles.endCurrent(DateTime(2026, 11, 20));
      await spend(DateTime(2026, 11, 22)); // in the gap
      await cycles.startNew(DateTime(2026, 11, 25));
      await spend(DateTime(2026, 11, 26));

      final all = await cycles.watchAll().first;
      expect(all[0].endAt, DateTime(2026, 11, 20));
      expect(all[1].startAt, DateTime(2026, 11, 25));

      final p = await periods();
      expect(p, hasLength(3)); // cycle, gap, cycle
      expect(p[1], (cycleId: null, start: DateTime(2026, 11, 20), end: DateTime(2026, 11, 25)));
      expect(await datesIn(p[1]), [DateTime(2026, 11, 22)]);
      expect(await datesIn(p[2]), [DateTime(2026, 11, 26)]);
    });

    test('with no cycle running, the time since is the newest period', () async {
      await cycles.startNew(DateTime(2026, 10, 25));
      await cycles.endCurrent(DateTime(2026, 11, 20));
      final infos = cyclePeriods(await cycles.watchAll().first);
      expect(infos.last.isAfterLastCycle, isTrue);
      expect(infos.last.label, 'No cycle running');
      expect(runningCycle(await cycles.watchAll().first), isNull);
    });

    test('limits: after the start, not in the future, only while one runs', () async {
      expect(() => cycles.endCurrent(DateTime(2026, 11, 1)), throwsA(isA<CycleException>()));
      await cycles.startNew(DateTime(2026, 10, 25));
      expect(() => cycles.endCurrent(DateTime(2026, 10, 24)), throwsA(isA<CycleException>()));
      expect(() => cycles.endCurrent(DateTime.now().add(const Duration(days: 2))), throwsA(isA<CycleException>()));
      await cycles.endCurrent(DateTime(2026, 11, 20));
      expect(() => cycles.endCurrent(DateTime(2026, 11, 21)), throwsA(isA<CycleException>()));
      // The next cycle can't start inside the one that ended.
      expect(() => cycles.startNew(DateTime(2026, 11, 19)), throwsA(isA<CycleException>()));
    });

    test('a gap gets its own budget key and chart label, not a month\'s', () async {
      await cycles.startNew(DateTime(2026, 10, 25));
      await cycles.endCurrent(DateTime(2026, 11, 20));
      final gap = cyclePeriods(await cycles.watchAll().first).last;
      expect(budgetKeyOf(gap), 'gap:${DateTime(2026, 11, 20).millisecondsSinceEpoch}');
      expect(shortLabelOf(gap), 'Gap');
    });

    test('reopen undoes it', () async {
      final id = await cycles.startNew(DateTime(2026, 10, 25));
      await cycles.endCurrent(DateTime(2026, 11, 20));
      await cycles.reopen(id);
      expect((await cycles.watchAll().first).single.endAt, isNull);
    });

    test('removing the cycle after a gap leaves the earlier one ended', () async {
      await cycles.startNew(DateTime(2026, 10, 25));
      await cycles.endCurrent(DateTime(2026, 11, 20));
      final id = await cycles.startNew(DateTime(2026, 11, 25)); // then Undo
      await cycles.remove(id);
      expect((await cycles.watchAll().first).single.endAt, DateTime(2026, 11, 20));
    });

    test('a start after a gap moves within the gap without touching the cycle before', () async {
      await cycles.startNew(DateTime(2026, 10, 25));
      await cycles.endCurrent(DateTime(2026, 11, 20));
      final id = await cycles.startNew(DateTime(2026, 11, 25));
      await cycles.moveStart(id, DateTime(2026, 11, 22));
      var all = await cycles.watchAll().first;
      expect(all[0].endAt, DateTime(2026, 11, 20));
      expect(all[1].startAt, DateTime(2026, 11, 22));
      expect(() => cycles.moveStart(id, DateTime(2026, 11, 19)), throwsA(isA<CycleException>()));
    });

    test('an end moves within the gap; back to back, the next start moves with it', () async {
      final first = await cycles.startNew(DateTime(2026, 9, 25));
      final second = await cycles.startNew(DateTime(2026, 10, 25));
      await cycles.endCurrent(DateTime(2026, 11, 20));
      await cycles.startNew(DateTime(2026, 11, 25));

      await cycles.moveEnd(second, DateTime(2026, 11, 24));
      var all = await cycles.watchAll().first;
      expect(all[1].endAt, DateTime(2026, 11, 24));
      expect(() => cycles.moveEnd(second, DateTime(2026, 11, 26)), throwsA(isA<CycleException>()));

      await cycles.moveEnd(first, DateTime(2026, 10, 20));
      all = await cycles.watchAll().first;
      expect(all[0].endAt, DateTime(2026, 10, 20));
      expect(all[1].startAt, DateTime(2026, 10, 20));
    });
  });

  // intl writes times with a narrow no-break space before AM/PM (U+202F).
  group('labels', () {
    Cycle c(DateTime start, [DateTime? end]) => Cycle(
        id: 'x', startAt: start, endAt: end, createdAt: start, updatedAt: start);
    final now = DateTime(2026, 12, 4, 10);

    test('open and closed cycles', () {
      expect(cycleLabel(c(DateTime(2026, 11, 25, 9)), now: now), 'Since Nov 25');
      expect(cycleDetail(c(DateTime(2026, 11, 25, 9)), now: now), 'Day 10 · started Nov 25, 2026, 9:00\u202fAM');
      // Ends at the moment the next starts (Nov 25, 9:00), so it shows Nov 25 as last day.
      final closed = c(DateTime(2026, 10, 25, 9), DateTime(2026, 11, 25, 9));
      expect(cycleLabel(closed, now: now), 'Oct 25 – Nov 25');
      expect(cycleDetail(closed, now: now), '32 days');
      // Ending exactly at midnight means the previous day was the last.
      expect(cycleLabel(c(DateTime(2026, 10, 25), DateTime(2026, 11, 25)), now: now), 'Oct 25 – Nov 24');
      expect(cycleLabel(c(DateTime(2025, 12, 25)), now: now), 'Since Dec 25, 2025');
    });

    test('cycleAt finds the cycle a moment falls in', () {
      final a = Cycle(id: 'a', startAt: DateTime(2026, 10, 25), endAt: DateTime(2026, 11, 25), createdAt: now, updatedAt: now);
      final b = Cycle(id: 'b', startAt: DateTime(2026, 11, 25), createdAt: now, updatedAt: now);
      expect(cycleAt(DateTime(2026, 10, 1), [a, b]), isNull);
      expect(cycleAt(DateTime(2026, 11, 24, 23), [a, b])?.id, 'a');
      expect(cycleAt(DateTime(2026, 11, 25), [a, b])?.id, 'b');
    });
  });
}
