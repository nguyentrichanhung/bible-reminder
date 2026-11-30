import 'usage.dart';

enum JournalPeriod { day, month, year }

class JournalBucket {
  const JournalBucket({
    required this.start,
    required this.seconds,
    required this.missingDays,
    required this.measuredDays,
    required this.hasPartialDay,
    required this.isMonth,
  });
  final DateTime start;
  final int? seconds;
  final int missingDays;
  final int measuredDays;
  final bool hasPartialDay;
  final bool isMonth;

  String get fullLabel => isMonth
      ? 'Tháng ${start.month}/${start.year}'
      : '${start.day}/${start.month}/${start.year}';
  String get axisLabel =>
      isMonth ? '${start.month}' : '${start.day}/${start.month}';
}

class Journal {
  static List<JournalBucket> build(
    JournalPeriod period,
    DateTime anchor,
    List<UsageDay> days, {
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
      JournalPeriod.day => 7,
      JournalPeriod.month => DateTime.utc(anchor.year, anchor.month + 1, 0).day,
      JournalPeriod.year => 12,
    };
    return List.generate(count, (index) {
      final start = switch (period) {
        JournalPeriod.day => DateTime.utc(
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
      var hasPartialDay = false;
      for (
        var date = start;
        date.isBefore(end) && !date.isAfter(today);
        date = DateTime.utc(date.year, date.month, date.day + 1)
      ) {
        final day = measured[key(date)];
        if (day == null) {
          missing++;
        } else {
          measuredDays++;
          sum += day.seconds!;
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
      }
      return JournalBucket(
        start: start,
        seconds: measuredDays > 0 ? sum : null,
        missingDays: missing,
        measuredDays: measuredDays,
        hasPartialDay: hasPartialDay,
        isMonth: period == JournalPeriod.year,
      );
    });
  }
}
