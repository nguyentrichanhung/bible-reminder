import 'package:bible_reminder/data/android_usage_source.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('selected reader usage from Android OS', (tester) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    final date =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final day = DayWindow(
      localDateKey: date,
      startUtc: start.toUtc(),
      endUtc: end.toUtc(),
    );
    final source = AndroidUsageSource(
      readerPackage: 'vn.biblereminder.testreader',
    );
    const liveRevoke = bool.fromEnvironment('LIVE_REVOKE');
    if (liveRevoke) {
      // ignore: avoid_print
      print('READY_FOR_GRANT');
      await Future<void>.delayed(const Duration(seconds: 15));
      final granted = await source.readDay(day);
      // ignore: avoid_print
      print('LIVE_GRANTED ${granted.status.name} ${granted.seconds}');
      expect(granted.status, UsageStatus.measured);
      final grantedRepeat = await source.readDay(day);
      expect(grantedRepeat.status, granted.status);
      expect(grantedRepeat.seconds, granted.seconds);
      // ignore: avoid_print
      print('READY_FOR_REVOKE');
      await Future<void>.delayed(const Duration(seconds: 15));
      final revoked = await source.readDay(day);
      // ignore: avoid_print
      print('LIVE_REVOKED ${revoked.status.name} ${revoked.seconds}');
      expect(revoked.status, UsageStatus.permissionMissing);
      // ignore: avoid_print
      print('READY_FOR_RESTORE');
      await Future<void>.delayed(const Duration(seconds: 15));
      final restored = await source.readDay(day);
      // ignore: avoid_print
      print('LIVE_RESTORED ${restored.status.name} ${restored.seconds}');
      expect(restored.status, UsageStatus.measured);
      return;
    }
    final result = await source.readDay(day);
    final repeat = await source.readDay(day);
    // Visible in integration-test output as device evidence.
    // ignore: avoid_print
    print(
      'OS usage: ${result.status.name} ${result.seconds}; repeated: ${repeat.status.name} ${repeat.seconds}',
    );
    const denied = bool.fromEnvironment('EXPECT_DENIED');
    expect(
      result.status,
      denied ? UsageStatus.permissionMissing : UsageStatus.measured,
    );
    expect(repeat.status, result.status);
    expect(repeat.seconds, result.seconds);
  });
}
