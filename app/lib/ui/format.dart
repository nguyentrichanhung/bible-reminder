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

String longDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${monthName(d.month)} ${d.day}';

String shortDate(DateTime d) =>
    '${_weekdays[d.weekday - 1].substring(0, 3)}, ${monthDay(d)}';

String monthDay(DateTime d) => '${monthName(d.month).substring(0, 3)} ${d.day}';

String monthName(int month) => _months[month - 1];

String weekdayInitial(DateTime d) => _weekdays[d.weekday - 1].substring(0, 2);
