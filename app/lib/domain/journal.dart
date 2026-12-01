import 'usage.dart';

enum JournalPeriod { week, month, year }

class JournalBucket {
  const JournalBucket({
    required this.start,
    required this.seconds,
    required this.missingDays,
    required this.measuredDays,
    required this.hasPartialDay,
    required this.isMonth,
    required this.goalReached,
    required this.reachedDays,
  });
  final DateTime start;
  final int? seconds;
  final int missingDays;
  final int measuredDays;
  final bool hasPartialDay;
  final bool isMonth;

  /// A day bucket reached its goal when it was measured and met its own goal.
  /// A month or year bucket means every measured day inside it reached theirs.
  final bool goalReached;
  final int reachedDays;
}

class Journal {
  static List<JournalBucket> build(
    JournalPeriod period,
    DateTime anchor,
    List<UsageDay> days, {
    required int currentGoalMinutes,
    Duration reportingOffset = Duration.zero,
  }) {
    final today = DateTime.utc(anchor.year, anchor.month, anchor.day);
    final measured = {
      for (final day in days)
        if (day.status == UsageStatus.measured) day.localDateKey: day,
    };
    String key(DateTime date) =>
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final count = switch (period) {
      JournalPeriod.week => 7,
      JournalPeriod.month => DateTime.utc(anchor.year, anchor.month + 1, 0).day,
      JournalPeriod.year => 12,
    };
    return List.generate(count, (index) {
      final start = switch (period) {
        JournalPeriod.week => DateTime.utc(
          today.year,
          today.month,
          today.day - 6 + index,
        ),
        JournalPeriod.month => DateTime.utc(today.year, today.month, index + 1),
        JournalPeriod.year => DateTime.utc(today.year, index + 1),
      };
      final end = period == JournalPeriod.year
          ? DateTime.utc(start.year, start.month + 1)
          : DateTime.utc(start.year, start.month, start.day + 1);
      var missing = 0;
      var sum = 0;
      var measuredDays = 0;
      var reachedDays = 0;
      var hasPartialDay = false;
      for (
        var date = start;
        date.isBefore(end) && !date.isAfter(today);
        date = DateTime.utc(date.year, date.month, date.day + 1)
      ) {
        final day = measured[key(date)];
        if (day == null) {
          missing++;
          continue;
        }
        measuredDays++;
        sum += day.seconds!;
        final goal = day.goalMinutes ?? currentGoalMinutes;
        if (day.seconds! >= goal * 60) reachedDays++;
        final dayEndUtc = DateTime.utc(
          date.year,
          date.month,
          date.day + 1,
        ).subtract(reportingOffset);
        if (date.isBefore(today) &&
            (day.observedAt == null || day.observedAt!.isBefore(dayEndUtc))) {
          hasPartialDay = true;
        }
      }
      return JournalBucket(
        start: start,
        seconds: measuredDays > 0 ? sum : null,
        missingDays: missing,
        measuredDays: measuredDays,
        hasPartialDay: hasPartialDay,
        isMonth: period == JournalPeriod.year,
        goalReached: measuredDays > 0 && reachedDays == measuredDays,
        reachedDays: reachedDays,
      );
    });
  }
}
