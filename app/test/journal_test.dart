import 'package:bible_reminder/domain/journal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:flutter_test/flutter_test.dart';

UsageDay day(String key, int seconds, {int? goalMinutes, DateTime? observedAt}) =>
    UsageDay(
      localDateKey: key,
      status: UsageStatus.measured,
      seconds: seconds,
      observedAt: observedAt,
      goalMinutes: goalMinutes,
    );

void main() {
  test('week has 7 buckets ending today', () {
    final week = Journal.build(
      JournalPeriod.week,
      DateTime.utc(2024, 2, 29),
      const [],
      currentGoalMinutes: 20,
    );
    expect(week.length, 7);
    expect(week.first.start, DateTime.utc(2024, 2, 23));
    expect(week.last.start, DateTime.utc(2024, 2, 29));
  });

  test("goalReached uses the day's own goal", () {
    final week = Journal.build(
      JournalPeriod.week,
      DateTime.utc(2024, 3, 3),
      [
        day('2024-03-01', 30 * 60, goalMinutes: 40),
        day('2024-03-02', 12 * 60),
        day('2024-03-03', 20 * 60),
      ],
      currentGoalMinutes: 20,
    );
    JournalBucket on(DateTime start) =>
        week.firstWhere((bucket) => bucket.start == start);
    // 30 min misses the 40 min goal it was measured against.
    expect(on(DateTime.utc(2024, 3, 1)).goalReached, isFalse);
    // 12 min falls back to the current 20 min goal.
    expect(on(DateTime.utc(2024, 3, 2)).goalReached, isFalse);
    expect(on(DateTime.utc(2024, 3, 3)).goalReached, isTrue);
    expect(on(DateTime.utc(2024, 3, 3)).reachedDays, 1);
  });

  test('missing day is no data, not 0 min', () {
    final week = Journal.build(
      JournalPeriod.week,
      DateTime.utc(2024, 2, 29),
      [day('2024-02-28', 0)],
      currentGoalMinutes: 20,
    );
    final measuredZero = week.firstWhere(
      (bucket) => bucket.start == DateTime.utc(2024, 2, 28),
    );
    expect(measuredZero.seconds, 0);
    expect(measuredZero.measuredDays, 1);
    expect(measuredZero.missingDays, 0);
    expect(measuredZero.goalReached, isFalse);

    final missing = week.firstWhere(
      (bucket) => bucket.start == DateTime.utc(2024, 2, 27),
    );
    expect(missing.seconds, isNull);
    expect(missing.measuredDays, 0);
    expect(missing.missingDays, 1);
    expect(missing.goalReached, isFalse);
  });

  test('month has one bucket per day and counts reached days', () {
    for (final entry in <DateTime, int>{
      DateTime(2023, 2, 15): 28,
      DateTime(2024, 2, 15): 29,
      DateTime(2024, 4, 15): 30,
      DateTime(2024, 5, 15): 31,
    }.entries) {
      expect(
        Journal.build(
          JournalPeriod.month,
          entry.key,
          const [],
          currentGoalMinutes: 20,
        ).length,
        entry.value,
      );
    }

    final march = Journal.build(
      JournalPeriod.month,
      DateTime.utc(2026, 3, 3),
      [
        day('2026-03-01', 20 * 60),
        day('2026-03-02', 5 * 60),
        day('2026-03-03', 60 * 60, goalMinutes: 60),
      ],
      currentGoalMinutes: 20,
    );
    expect(march.length, 31);
    expect(march[0].goalReached, isTrue);
    expect(march[1].goalReached, isFalse);
    expect(march[2].goalReached, isTrue);
    expect(march.fold<int>(0, (sum, bucket) => sum + bucket.reachedDays), 2);
    expect(march[3].seconds, isNull);
    expect(march[3].goalReached, isFalse);
  });

  test('year has 12 monthly buckets and counts reached days', () {
    final year = Journal.build(
      JournalPeriod.year,
      DateTime.utc(2026, 3, 15),
      [
        day('2026-01-05', 25 * 60),
        day('2026-01-06', 25 * 60),
        day('2026-02-02', 5 * 60),
      ],
      currentGoalMinutes: 20,
    );
    expect(year.length, 12);
    expect(year[0].isMonth, isTrue);
    expect(year[0].seconds, 50 * 60);
    expect(year[0].reachedDays, 2);
    expect(year[1].reachedDays, 0);
    expect(year[11].seconds, isNull);
  });

  test('a partial day stays partial until its reporting day ends', () {
    JournalBucket first(List<UsageDay> days) => Journal.build(
      JournalPeriod.week,
      DateTime.utc(2026, 3, 2),
      days,
      currentGoalMinutes: 20,
      reportingOffset: const Duration(hours: 7),
    ).firstWhere((bucket) => bucket.start == DateTime.utc(2026, 3, 1));

    expect(
      first([
        day(
          '2026-03-01',
          12 * 60,
          observedAt: DateTime.utc(2026, 3, 1, 5),
        ),
      ]).hasPartialDay,
      isTrue,
    );
    expect(
      first([
        day(
          '2026-03-01',
          13 * 60,
          observedAt: DateTime.utc(2026, 3, 1, 20),
        ),
      ]).hasPartialDay,
      isFalse,
    );
  });
}
