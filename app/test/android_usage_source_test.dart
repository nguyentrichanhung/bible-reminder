import 'package:bible_reminder/data/android_usage_source.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('vn.biblereminder/usage');
  final day = DayWindow(
    localDateKey: '2026-12-01',
    startUtc: DateTime.utc(2026, 12, 1),
    endUtc: DateTime.utc(2026, 12, 2),
  );
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );
  test('empty package is unavailable without calling Android', () async {
    final value = await AndroidUsageSource(readerPackage: '').readDay(day);
    expect(value.status, UsageStatus.unavailable);
    expect(value.seconds, isNull);
  });
  test('passes package, reporting date and UTC window and maps a measured response', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'readSelectedAppDay');
          expect(call.arguments, {
            'package': 'reader',
            'date': day.localDateKey,
            'startUtcMs': day.startUtc.millisecondsSinceEpoch,
            'endUtcMs': day.endUtc.millisecondsSinceEpoch,
            'countFromMs': null,
          });
          return {
            'date': day.localDateKey,
            'status': 'measured',
            'seconds': 12,
          };
        });
    final value = await AndroidUsageSource(readerPackage: 'reader')
        .readDay(day);
    expect(value.status, UsageStatus.measured);
    expect(value.seconds, 12);
  });
  test('the switch cutoff travels as countFromMs', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(
            (call.arguments as Map)['countFromMs'],
            DateTime.utc(2026, 12, 1, 10).millisecondsSinceEpoch,
          );
          return {
            'date': day.localDateKey,
            'status': 'measured',
            'seconds': 12,
          };
        });
    final value = await AndroidUsageSource(readerPackage: 'reader').readDay(
      DayWindow(
        localDateKey: day.localDateKey,
        startUtc: day.startUtc,
        endUtc: day.endUtc,
        countFrom: DateTime.utc(2026, 12, 1, 10),
      ),
    );
    expect(value.status, UsageStatus.measured);
  });
  test('a removed reading app maps to readerMissing', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => {
            'date': day.localDateKey,
            'status': 'readerMissing',
          },
        );
    final value = await AndroidUsageSource(readerPackage: 'reader')
        .readDay(day);
    expect(value.status, UsageStatus.readerMissing);
    expect(value.seconds, isNull);
  });
  test('permission denial never becomes zero', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => {
            'date': day.localDateKey,
            'status': 'permissionMissing',
          },
        );
    final value = await AndroidUsageSource(readerPackage: 'reader')
        .readDay(day);
    expect(value.status, UsageStatus.permissionMissing);
    expect(value.seconds, isNull);
  });
}
