import 'dart:async';
import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/reminder_channel.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/album.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/journal.dart';
import 'package:bible_reminder/domain/milestones.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class RecordingSource implements UsageSource {
  RecordingSource({this.status = UsageStatus.measured, this.seconds = 1200});

  UsageStatus status;
  int? seconds;
  String? measuredDateKey;
  final askedKeys = <String>[];
  final windows = <DayWindow>[];

  /// Blocks the next read; [entered] completes once that read is waiting.
  Completer<void>? gate;
  final entered = Completer<void>();

  @override
  bool get countsAsMeasurement => true;

  @override
  Future<UsageDay> readDay(DayWindow day) async {
    askedKeys.add(day.localDateKey);
    windows.add(day);
    final key = day.localDateKey;
    final result = measuredDateKey != null && measuredDateKey != key
        ? UsageStatus.pending
        : status;
    final usage = UsageDay(
      localDateKey: key,
      status: result,
      seconds: result == UsageStatus.measured ? seconds : null,
    );
    final waiting = gate;
    if (waiting != null) {
      gate = null;
      entered.complete();
      await waiting.future;
    }
    return usage;
  }
}

/// A store that can hold the reader save, so a refresh can start while the
/// choice is still being persisted, or fail that save.
class GatedStore implements LocalStore {
  GatedStore(this._inner);

  final LocalStore _inner;
  Completer<void>? gate;
  final writing = Completer<void>();
  bool failSave = false;

  @override
  Future<void> saveReader({
    required String package,
    required String label,
    required DateTime since,
  }) async {
    if (failSave) throw StateError('reader save failed');
    final held = gate;
    if (held != null) {
      gate = null;
      writing.complete();
      await held.future;
    }
    await _inner.saveReader(package: package, label: label, since: since);
  }

  @override
  Future<void> writeSetting(String key, String? value) =>
      _inner.writeSetting(key, value);
  @override
  Future<void> close() => _inner.close();
  @override
  Future<Goal?> loadGoal() => _inner.loadGoal();
  @override
  Future<void> saveGoal(Goal goal) => _inner.saveGoal(goal);
  @override
  Future<String?> readSetting(String key) => _inner.readSetting(key);
  @override
  Future<Duration> reportingOffset(Duration deviceOffset) =>
      _inner.reportingOffset(deviceOffset);
  @override
  Future<UsageDay> upsertMeasuredDay(
    UsageDay day, {
    required int goalMinutes,
    required bool isToday,
    required DateTime now,
  }) => _inner.upsertMeasuredDay(
    day,
    goalMinutes: goalMinutes,
    isToday: isToday,
    now: now,
  );
  @override
  Future<Album> readAlbum({DateTime? now}) => _inner.readAlbum(now: now);
  @override
  Future<int> totalSeconds() => _inner.totalSeconds();
  @override
  Future<int> goalDays() => _inner.goalDays();
  @override
  Future<List<Milestone>> readMilestones() => _inner.readMilestones();
  @override
  Future<void> markMilestonesSeen(Set<String> codes) =>
      _inner.markMilestonesSeen(codes);
  @override
  Future<List<UsageDay>> readDays(String fromDateKey, String untilDateKey) =>
      _inner.readDays(fromDateKey, untilDateKey);
}

class FakeReminder extends ReminderChannel {
  FakeReminder({this.granted = true})
    : super(const MethodChannel('test/reminder'));

  final bool granted;
  final scheduled =
      <
        ({
          int minutesOfDay,
          String? package,
          int goalMinutes,
          Duration offset,
          DateTime? readerSince,
        })
      >[];
  int cancels = 0;
  bool failSchedule = false;
  final today = <({String dateKey, int? seconds})>[];

  @override
  Future<void> updateToday({required String dateKey, int? seconds}) async =>
      today.add((dateKey: dateKey, seconds: seconds));

  @override
  Future<void> schedule({
    required int minutesOfDay,
    String? package,
    required int goalMinutes,
    required Duration offset,
    DateTime? readerSince,
  }) async {
    if (failSchedule) throw StateError('schedule failed');
    scheduled.add((
      minutesOfDay: minutesOfDay,
      package: package,
      goalMinutes: goalMinutes,
      offset: offset,
      readerSince: readerSince,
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
      controller.days
          .firstWhere((day) => day.localDateKey == '2026-11-29')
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
    expect(controller.monthSeconds, isNull);
    expect(controller.yearSeconds, isNull);
  });

  test(
    'a later refresh wins when the earlier one is already reading',
    () async {
      final source = RecordingSource(status: UsageStatus.pending);
      final controller = controllerFor(source);
      await controller.load();

      source.status = UsageStatus.measured;
      source.seconds = 900;
      final gate = Completer<void>();
      source.gate = gate;
      final earlier = controller.refresh();
      await source.entered.future;

      source.status = UsageStatus.pending;
      source.seconds = null;
      await controller.refresh();
      expect(controller.today!.status, UsageStatus.pending);

      gate.complete();
      await earlier;

      expect(controller.today!.status, UsageStatus.pending);
      expect(controller.today!.seconds, isNull);
      expect(controller.days.last.localDateKey, '2026-12-01');
      expect(await store.readDays('2026-11-25', '2026-12-02'), isEmpty);
    },
  );

  test('a refresh during the reader switch measures nothing', () async {
      final oldReader = RecordingSource(status: UsageStatus.pending);
      final newReader = RecordingSource(seconds: 120);
      final gated = GatedStore(store);
      final controller = AppController(
        store: gated,
        sourceFor: (readerPackage) =>
            readerPackage == 'b' ? newReader : oldReader,
        clock: () => DateTime.utc(2026, 12, 1, 10),
        deviceOffset: () => Duration.zero,
        platform: TargetPlatform.android,
      );
      await controller.load();
      expect(await store.readDays('2026-11-25', '2026-12-02'), isEmpty);
      oldReader.askedKeys.clear();

      final release = Completer<void>();
      gated.gate = release;
      final switching = controller.setReader('b', 'Reader B');
      await gated.writing.future;
      // R29: the live reader only changes once every write succeeded.
      expect(controller.readerPackage, 'com.reader');

      // The choice is still being persisted while this refresh runs.
      await controller.refresh();

      expect(oldReader.askedKeys, isEmpty);
      expect(newReader.askedKeys, isEmpty);

      release.complete();
      await switching;
      expect(controller.readerPackage, 'b');
      expect(newReader.askedKeys, ['2026-12-01']);
      expect(controller.today!.seconds, 120);
    },
  );

  test('a failed reader save leaves every stored setting alone', () async {
    final oldReader = RecordingSource(seconds: 1200);
    final newReader = RecordingSource(seconds: 60);
    final gated = GatedStore(store)..failSave = true;
    final controller = AppController(
      store: gated,
      sourceFor: (readerPackage) =>
          readerPackage == 'b' ? newReader : oldReader,
      clock: () => DateTime.utc(2026, 12, 1, 10),
      deviceOffset: () => Duration.zero,
      platform: TargetPlatform.android,
    );
    await store.writeSetting(Setting.readerSince, '1764576000000');
    await controller.load();
    oldReader.askedKeys.clear();

    await expectLater(
      controller.setReader('b', 'Reader B'),
      throwsA(isA<StateError>()),
    );

    expect(controller.readerPackage, 'com.reader');
    expect(controller.readerLabel, isNull);
    expect(await store.readSetting(Setting.readerPackage), 'com.reader');
    expect(await store.readSetting(Setting.readerLabel), isNull);
    expect(await store.readSetting(Setting.readerSince), '1764576000000');

    // A resume still measures the old reader, never the reader that failed.
    await controller.refresh();
    expect(newReader.askedKeys, isEmpty);
    expect(oldReader.askedKeys, contains('2026-12-01'));
  });

  test('a reader switch never credits days before the switch', () async {
    final first = RecordingSource(seconds: 1200);
    final second = RecordingSource(seconds: 90000)
      ..measuredDateKey = '2026-11-25';
    final controller = controllerFor(
      first,
      sourceFor: (readerPackage) => readerPackage == 'b' ? second : first,
    );
    await controller.load();
    final before = {
      for (final day in await store.readDays('2026-11-25', '2026-12-02'))
        day.localDateKey: day.seconds,
    };
    final albumBefore = (await store.readAlbum()).unlockedPieceIds;
    final milestonesBefore = {
      for (final milestone in await store.readMilestones()) milestone.code,
    };
    expect(milestonesBefore, contains('goal-days:7'));

    await controller.setReader('b', 'Reader B');

    expect(second.askedKeys, ['2026-12-01']);
    final after = {
      for (final day in await store.readDays('2026-11-25', '2026-12-02'))
        day.localDateKey: day.seconds,
    };
    expect(after, before);
    expect((await store.readAlbum()).unlockedPieceIds, albumBefore);
    expect(
      {for (final milestone in await store.readMilestones()) milestone.code},
      milestonesBefore,
    );
  });

  test('reselecting the same reader keeps its cutoff', () async {
    var now = DateTime.utc(2026, 12, 1, 10);
    final first = RecordingSource(status: UsageStatus.pending);
    final second = RecordingSource(seconds: 120);
    final controller = AppController(
      store: store,
      sourceFor: (readerPackage) => readerPackage == 'b' ? second : first,
      clock: () => now,
      deviceOffset: () => Duration.zero,
      platform: TargetPlatform.android,
    );
    await controller.load();
    await controller.setReader('b', 'Reader B');
    final since = await store.readSetting(Setting.readerSince);
    second.askedKeys.clear();

    now = DateTime.utc(2026, 12, 1, 11);
    await controller.setReader('b', 'Reader B');

    expect(await store.readSetting(Setting.readerSince), since);
    expect(second.askedKeys, isEmpty);

    await controller.setReader('b', 'Reader B2');

    expect(controller.readerLabel, 'Reader B2');
    expect(await store.readSetting(Setting.readerLabel), 'Reader B2');
    expect(await store.readSetting(Setting.readerSince), since);
    expect(second.askedKeys, isEmpty);
  });

  test('a same-day reader switch measures from the switch', () async {
    final first = RecordingSource(status: UsageStatus.pending);
    final second = RecordingSource(seconds: 120);
    final controller = controllerFor(
      first,
      sourceFor: (readerPackage) => readerPackage == 'b' ? second : first,
    );
    await controller.load();

    await controller.setReader('b', 'Reader B');

    final window = second.windows.single;
    expect(window.localDateKey, '2026-12-01');
    expect(window.startUtc, DateTime.utc(2026, 12, 1));
    expect(window.endUtc, DateTime.utc(2026, 12, 2));
    expect(window.countFrom, DateTime.utc(2026, 12, 1, 10));
  });

  test('without a stored switch time catch-up keeps whole days', () async {
    final source = RecordingSource();
    await controllerFor(source).load();

    expect(source.windows.first.startUtc, DateTime.utc(2026, 11, 25));
  });

  test('an old reader cannot publish or store after a reader switch', () async {
    final oldReader = RecordingSource(status: UsageStatus.pending);
    final newReader = RecordingSource(seconds: 120);
    final controller = controllerFor(
      oldReader,
      sourceFor: (readerPackage) =>
          readerPackage == 'new' ? newReader : oldReader,
    );
    await controller.load();
    expect(await store.readDays('2026-11-25', '2026-12-02'), isEmpty);

    oldReader.status = UsageStatus.measured;
    oldReader.seconds = 900;
    final gate = Completer<void>();
    oldReader.gate = gate;
    final earlier = controller.refresh();
    await oldReader.entered.future;

    await controller.setReader('new', 'Reader B');
    expect(controller.today!.seconds, 120);

    gate.complete();
    await earlier;

    expect(controller.readerPackage, 'new');
    expect(controller.today!.seconds, 120);
    final stored = await store.readDays('2026-11-25', '2026-12-02');
    expect(stored.map((day) => day.seconds), everyElement(120));
  });

  test('catch-up starts at an install date inside the last week', () async {
    await store.writeSetting(Setting.installDate, '2026-11-28');
    final source = RecordingSource();
    final controller = controllerFor(source);

    await controller.load();

    expect(source.askedKeys, [
      '2026-11-28',
      '2026-11-29',
      '2026-11-30',
      '2026-12-01',
    ]);
  });

  test('a non-measured today keeps its status in the day list', () async {
    for (final status in [
      UsageStatus.pending,
      UsageStatus.unavailable,
      UsageStatus.permissionMissing,
      UsageStatus.reportOnly,
    ]) {
      final controller = controllerFor(RecordingSource(status: status));
      await controller.load();

      expect(controller.today!.status, status, reason: '$status');
      expect(controller.today!.seconds, isNull, reason: '$status');
      final latest = controller.days.last;
      expect(latest.localDateKey, '2026-12-01', reason: '$status');
      expect(latest.status, status, reason: '$status');
    }
  });

  test('hours stored today survive a non-measured refresh', () async {
    await store.upsertMeasuredDay(
      UsageDay(
        localDateKey: '2026-12-01',
        status: UsageStatus.measured,
        seconds: 720,
      ),
      goalMinutes: 20,
      isToday: true,
      now: DateTime.utc(2026, 12, 1, 10),
    );
    final controller = controllerFor(
      RecordingSource(status: UsageStatus.pending),
    );

    await controller.load();

    expect(controller.today!.status, UsageStatus.pending);
    expect(controller.monthSeconds, 720);
    expect(controller.yearSeconds, 720);
    final stored = await store.readDays('2026-12-01', '2026-12-02');
    expect(stored.single.seconds, 720);
  });

  test('the reporting day rolls over and keeps 1 March partial', () async {
    var now = DateTime.utc(2026, 3, 1, 5);
    var offset = const Duration(hours: 7);
    // The first read of 1 March happens early in its reporting day.
    final source = RecordingSource(seconds: 720)
      ..measuredDateKey = '2026-03-01';
    final controller = AppController(
      store: store,
      sourceFor: (_) => source,
      clock: () => now,
      deviceOffset: () => offset,
      platform: TargetPlatform.android,
    );
    await store.writeSetting(Setting.installDate, '2026-02-20');

    await controller.load();
    expect(controller.today!.localDateKey, '2026-03-01');
    expect(controller.today!.seconds, 720);
    expect(controller.reportingOffset, const Duration(hours: 7));

    // Reporting midnight passes; the captured offset still applies, and the
    // still-unmeasured 1 March reading comes back pending.
    now = DateTime.utc(2026, 3, 1, 17, 1);
    offset = Duration.zero;
    source.status = UsageStatus.pending;
    source.seconds = null;
    await controller.refresh();
    expect(controller.today!.localDateKey, '2026-03-02');
    expect(controller.today!.status, UsageStatus.pending);
    UsageDay day(String key) =>
        controller.days.firstWhere((entry) => entry.localDateKey == key);
    JournalBucket march1() => Journal.build(
      JournalPeriod.week,
      controller.anchor!,
      controller.days,
      currentGoalMinutes: controller.goal!.minutes,
      reportingOffset: controller.reportingOffset,
    ).firstWhere((bucket) => bucket.start == DateTime.utc(2026, 3, 1));
    // The pending refresh keeps the early reading, which stays partial.
    expect(day('2026-03-01').status, UsageStatus.measured);
    expect(day('2026-03-01').seconds, 720);
    expect(march1().seconds, 720);
    expect(march1().hasPartialDay, isTrue);

    // The next refresh measures the whole of 1 March, so it stops being partial.
    source.status = UsageStatus.measured;
    source.seconds = 780;
    await controller.refresh();
    expect(day('2026-03-01').seconds, 780);
    expect(march1().seconds, 780);
    expect(march1().hasPartialDay, isFalse);
  });

  test('a refresh hands today\'s stored credit to the reminder', () async {
    await store.upsertMeasuredDay(
      UsageDay(
        localDateKey: '2026-12-01',
        status: UsageStatus.measured,
        seconds: 2280,
      ),
      goalMinutes: 20,
      isToday: true,
      now: DateTime.utc(2026, 12, 1, 8),
    );
    final reminder = FakeReminder();
    final controller = controllerFor(
      RecordingSource(status: UsageStatus.pending),
      reminder: reminder,
    );

    await controller.load();

    expect(reminder.today, [(dateKey: '2026-12-01', seconds: 2280)]);
  });

  test('a day with no stored credit sends null', () async {
    final reminder = FakeReminder();
    final controller = controllerFor(
      RecordingSource(status: UsageStatus.permissionMissing),
      reminder: reminder,
    );

    await controller.load();

    expect(reminder.today, [(dateKey: '2026-12-01', seconds: null)]);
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
        readerSince: null,
      ),
    ]);
  });

  test('the reminder configuration carries the reader cutoff', () async {
    await store.writeSetting(Setting.reminderEnabled, '1');
    await store.writeSetting(Setting.readerSince, '1764576000000');
    final reminder = FakeReminder();
    final controller = controllerFor(RecordingSource(), reminder: reminder);

    await controller.load();

    expect(
      reminder.scheduled.single.readerSince,
      DateTime.fromMillisecondsSinceEpoch(1764576000000, isUtc: true),
    );
  });

  test('a failing alarm does not stop the app loading', () async {
    await store.writeSetting(Setting.reminderEnabled, '1');
    final reminder = FakeReminder()..failSchedule = true;
    final controller = controllerFor(RecordingSource(), reminder: reminder);

    await controller.load();

    expect(controller.loaded, isTrue);
    expect(controller.reminderEnabled, isTrue);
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
