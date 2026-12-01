import 'package:bible_reminder/ui/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatDuration', () {
    expect(formatDuration(0), '0 min');
    expect(formatDuration(14 * 60 + 59), '14 min');
    expect(formatDuration(120 * 60), '2 h');
    expect(formatDuration(220 * 60), '3 h 40 min');
  });
  test('dates', () {
    final d = DateTime.utc(2026, 12, 1);
    expect(longDate(d), 'Tuesday, December 1');
    expect(shortDate(DateTime.utc(2026, 11, 30)), 'Mon, Nov 30');
    expect(monthDay(DateTime.utc(2026, 11, 25)), 'Nov 25');
    expect(weekdayInitial(d), 'Tu');
  });
}
