import 'package:bible_reminder/ui/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatDuration', () {
    expect(formatDuration(0), '0 min');
    expect(formatDuration(14 * 60 + 59), '14 min');
    expect(formatDuration(120 * 60), '2 h');
    expect(formatDuration(220 * 60), '3 h 40 min');
  });
  test('relativeTime', () {
    final now = DateTime.utc(2026, 12, 2, 12);
    DateTime ago(Duration d) => now.subtract(d);

    expect(relativeTime(now, now), 'just now');
    expect(relativeTime(ago(const Duration(seconds: 59)), now), 'just now');
    expect(relativeTime(ago(const Duration(seconds: 60)), now), '1 min ago');
    expect(relativeTime(ago(const Duration(minutes: 59)), now), '59 min ago');
    expect(relativeTime(ago(const Duration(minutes: 60)), now), '1 h ago');
    expect(relativeTime(ago(const Duration(hours: 23)), now), '23 h ago');
    expect(relativeTime(ago(const Duration(hours: 24)), now), '1 d ago');
    expect(relativeTime(ago(const Duration(days: 6)), now), '6 d ago');
    expect(relativeTime(ago(const Duration(days: 7)), now), 'Nov 25');
    expect(relativeTime(now.add(const Duration(minutes: 5)), now), 'just now');
  });

  test('dates', () {
    final d = DateTime.utc(2026, 12, 1);
    expect(longDate(d), 'Tuesday, December 1');
    expect(shortDate(DateTime.utc(2026, 11, 30)), 'Mon, Nov 30');
    expect(monthDay(DateTime.utc(2026, 11, 25)), 'Nov 25');
    expect(weekdayInitial(d), 'Tu');
  });
}
