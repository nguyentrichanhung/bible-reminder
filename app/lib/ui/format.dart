import 'strings.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// `14 min`, `2 h`, `3 h 40 min`; a partial minute is dropped.
String formatDuration(int seconds) {
  final totalMinutes = seconds ~/ 60;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '$totalMinutes min';
  return minutes == 0 ? '$hours h' : '$hours h $minutes min';
}

/// `just now`, `14 min ago`, `2 h ago`, `3 d ago`, then the date.
String relativeTime(DateTime then, DateTime now) {
  final elapsed = now.difference(then);
  if (elapsed.inMinutes < 1) return S.justNow;
  if (elapsed.inMinutes < 60) return S.minAgo(elapsed.inMinutes);
  if (elapsed.inHours < 24) return S.hoursAgo(elapsed.inHours);
  if (elapsed.inDays < 7) return S.daysAgo(elapsed.inDays);
  return monthDay(then);
}

String longDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${monthName(d.month)} ${d.day}';

String shortDate(DateTime d) =>
    '${_weekdays[d.weekday - 1].substring(0, 3)}, ${monthDay(d)}';

String monthDay(DateTime d) => '${monthName(d.month).substring(0, 3)} ${d.day}';

String monthName(int month) => _months[month - 1];

String weekdayInitial(DateTime d) => _weekdays[d.weekday - 1].substring(0, 2);
