import 'dart:async';
import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/reminder_channel.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class RecordingSource implements UsageSource {
  RecordingSource({this.status = UsageStatus.measured, this.seconds = 1200});

  UsageStatus status;
  int? seconds;
  final askedKeys = <String>[];
  Completer<void>? gate;

  @override
  bool get countsAsMeasurement => true;

  @override
  Future<UsageDay> readDay(DayWindow day) async {
    askedKeys.add(day.localDateKey);
    final waiting = gate;
    if (waiting != null) {
      gate = null;
      await waiting.future;
    }
    return UsageDay(
      localDateKey: day.localDateKey,
      status: status,
      seconds: status == UsageStatus.measured ? seconds : null,
    );
  }
}

class FakeReminder extends ReminderChannel {
  FakeReminder({this.granted = true})
    : super(const MethodChannel('test/reminder'));

  final bool granted;
  final scheduled =
      <({int minutesOfDay, String? package, int goalMinutes, Duration offset})>[];
  int cancels = 0;

  @override
  Future<void> schedule({
    required int minutesOfDay,
    String? package,
    required int goalMinutes,
    required Duration offset,
  }) async {
    scheduled.add((
      minutesOfDay: minutesOfDay,
      package: package,
      goalMinutes: goalMinutes,
      offset: offset,
    ));
  }

  @override
  Future<void> cancel() async => cancels++;

  @override
  Future<bool> requestPermission() async => granted;
}

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late LocalStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: '${dir.path}/test.db',
    );
    await store.saveGoal(Goal.parse('20')!);
    await store.writeSetting(Setting.installDate, '2026-11-20');
    await store.writeSetting(Setting.readerPackage, 'com.reader');
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  AppController controllerFor(
    RecordingSource source, {
    Duration offset = Duration.zero,
    TargetPlatform platform = TargetPlatform.android,
    ReminderChannel? reminder,
    UsageSource Function(String? readerPackage)? sourceFor,
  }) => AppController(
    store: store,
    sourceFor: sourceFor ?? (_) => source,
    clock: () => DateTime.utc(2026, 12, 1, 10),
    deviceOffset: () => offset,
    platform: platform,
    reminder: reminder,
  );

  test('catch-up measures from install date, at most 7 days', () async {
    final source = RecordingSource();
    final controller = controllerFor(source);

    await controller.load();

    expect(source.askedKeys, [
      '2026-11-25',
      '2026-11-26',
      '2026-11-27',
      '2026-11-28',
      '2026-11-29',
      '2026-11-30',
      '2026-12-01',
    ]);
    expect(controller.today!.localDateKey, '2026-12-01');
    expect(controller.today!.status, UsageStatus.measured);
    expect(controller.loaded, isTrue);
  });

  test('catch-up stores days read while the app was closed', () async {
    final source = RecordingSource(seconds: 1200);
    final controller = controllerFor(source);

    await controller.load();

    final stored = await store.readDays('2026-11-25', '2026-12-02');
    expect(
      stored.firstWhere((day) => day.localDateKey == '2026-11-29').seconds,
      1200,
    );
    expect(
      controller.days.firstWhere((day) => day.localDateKey == '2026-11-29')
          .seconds,
      1200,
    );
    expect(controller.monthSeconds, 1200);
    expect(controller.yearSeconds, 8400);
  });

  test("switching reader keeps history and today's minutes", () async {
    final first = RecordingSource(seconds: 900);
    final second = RecordingSource(seconds: 120);
    final controller = controllerFor(
      first,
      sourceFor: (readerPackage) => readerPackage == 'b' ? second : first,
    );
    await controller.load();
    expect(controller.today!.seconds, 900);
    final before = {
      for (final day in await store.readDays('2026-11-25', '2026-12-02'))
        day.localDateKey: day.seconds,
    };

    await controller.setReader('b', 'Reader B');

    expect(controller.readerPackage, 'b');
    expect(controller.readerLabel, 'Reader B');
    expect(controller.today!.seconds, 900);
    final after = {
      for (final day in await store.readDays('2026-11-25', '2026-12-02'))
        day.localDateKey: day.seconds,
    };
    expect(after, before);
    expect(second.askedKeys, contains('2026-12-01'));
    expect(await store.readSetting(Setting.readerPackage), 'b');
    expect(await store.readSetting(Setting.readerLabel), 'Reader B');
  });

  test('no reader on Android stays unavailable and stores nothing', () async {
    await store.writeSetting(Setting.readerPackage, null);
    final source = RecordingSource();
    final controller = controllerFor(source);

    await controller.load();

    expect(controller.readerPackage, isNull);
    expect(controller.today!.status, UsageStatus.unavailable);
    expect(controller.today!.seconds, isNull);
    expect(source.askedKeys, isEmpty);
    expect(await store.readDays('2026-01-01', '2027-01-01'), isEmpty);
    expect(controller.monthSeconds, 0);
    expect(controller.yearSeconds, 0);
  });

  test('a later refresh wins over one that finishes earlier', () async {
    final source = RecordingSource(seconds: 900);
    final controller = controllerFor(source);
    await controller.load();

    source.gate = Completer<void>();
    final earlier = controller.refresh();
    source.status = UsageStatus.pending;
    source.seconds = null;
    final later = controller.refresh();
    source.gate?.complete();
    await earlier;
    await later;

    expect(controller.today!.status, UsageStatus.pending);
    expect(controller.today!.seconds, isNull);
    expect(controller.days.last.localDateKey, '2026-12-01');
  });

  test('saving a goal re-evaluates today with the new goal', () async {
    final controller = controllerFor(RecordingSource(seconds: 900));
    await controller.load();
    expect(controller.today!.goalMinutes, 20);

    await controller.saveGoal(Goal.parse('30')!);

    expect(controller.goal!.minutes, 30);
    final stored = await store.readDays('2026-12-01', '2026-12-02');
    expect(stored.single.goalMinutes, 30);
    expect(controller.today!.goalMinutes, 30);
  });

  test('completing onboarding is persisted', () async {
    final controller = controllerFor(RecordingSource());
    await controller.load();
    expect(controller.onboardingDone, isFalse);

    await controller.completeOnboarding();

    expect(controller.onboardingDone, isTrue);
    expect(await store.readSetting(Setting.onboardingDone), '1');
  });

  test('an enabled reminder is rescheduled on start', () async {
    await store.writeSetting(Setting.reminderEnabled, '1');
    await store.writeSetting(Setting.reminderMinutes, '390');
    await store.writeSetting(Setting.readerPackage, 'com.reader');
    final reminder = FakeReminder();
    final controller = controllerFor(RecordingSource(), reminder: reminder);

    await controller.load();

    expect(controller.reminderEnabled, isTrue);
    expect(controller.reminderMinutes, 390);
    expect(reminder.scheduled, [
      (
        minutesOfDay: 390,
        package: 'com.reader',
        goalMinutes: 20,
        offset: Duration.zero,
      ),
    ]);
  });

  test('denied permission leaves the reminder off', () async {
    final reminder = FakeReminder(granted: false);
    final controller = controllerFor(RecordingSource(), reminder: reminder);
    await controller.load();

    expect(await controller.setReminder(enabled: true), isFalse);
    expect(controller.reminderEnabled, isFalse);
    expect(reminder.scheduled, isEmpty);
  });

  test('the reminder is a no-op away from Android', () async {
    final controller = controllerFor(
      RecordingSource(),
      platform: TargetPlatform.iOS,
    );
    await controller.load();

    expect(await controller.setReminder(enabled: true, minutes: 480), isTrue);
    expect(controller.reminderEnabled, isFalse);
    expect(controller.reminderMinutes, 420);
    expect(await store.readSetting(Setting.reminderEnabled), isNull);
  });
}
