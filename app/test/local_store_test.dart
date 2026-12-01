import 'dart:async';
import 'dart:io';

import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/refresh_coordinator.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeSource implements UsageSource {
  @override
  bool get countsAsMeasurement => true;
  final calls = List.generate(3, (_) => Completer<UsageDay>());
  var count = 0;
  @override
  Future<UsageDay> readDay(DayWindow day) => calls[count++].future;
}

class StaticSource implements UsageSource {
  StaticSource(this.day);
  final UsageDay day;
  @override
  bool get countsAsMeasurement => true;
  @override
  Future<UsageDay> readDay(DayWindow window) async => day;
}

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late LocalStore store;
  final t0 = DateTime.utc(2026, 11, 28, 12);
  final t1 = DateTime.utc(2026, 11, 29);
  UsageDay measured(String date, int seconds) => UsageDay(
    localDateKey: date,
    status: UsageStatus.measured,
    seconds: seconds,
  );
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('bible-store-');
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: '${directory.path}/test.db',
    );
  });
  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test('upsert keeps the larger seconds for a date', () async {
    await store.upsertMeasuredDay(
      measured('2026-11-28', 1500),
      goalMinutes: 20,
      isToday: false,
      now: t0,
    );
    await store.upsertMeasuredDay(
      measured('2026-11-28', 300),
      goalMinutes: 20,
      isToday: false,
      now: t1,
    );
    expect(
      (await store.readDays('2026-11-28', '2026-11-29')).single.seconds,
      1500,
    );
  });
  test('goal_minutes is fixed for past days', () async {
    await store.upsertMeasuredDay(
      measured('2026-11-28', 900),
      goalMinutes: 15,
      isToday: true,
      now: t0,
    );
    await store.upsertMeasuredDay(
      measured('2026-11-28', 1000),
      goalMinutes: 30,
      isToday: false,
      now: t1,
    );
    expect(
      (await store.readDays('2026-11-28', '2026-11-29')).single.goalMinutes,
      15,
    );
  });
  test('today takes the new goal', () async {
    await store.upsertMeasuredDay(
      measured('2026-11-28', 900),
      goalMinutes: 15,
      isToday: true,
      now: t0,
    );
    await store.upsertMeasuredDay(
      measured('2026-11-28', 1000),
      goalMinutes: 30,
      isToday: true,
      now: t1,
    );
    final day = (await store.readDays('2026-11-28', '2026-11-29')).single;
    expect(day.goalMinutes, 30);
    expect(day.seconds, 1000);
  });
  test('non-measured days are never stored', () async {
    for (final status in UsageStatus.values.where(
      (s) => s != UsageStatus.measured,
    )) {
      await store.upsertMeasuredDay(
        UsageDay(localDateKey: '2026-11-28', status: status),
        goalMinutes: 20,
        isToday: false,
        now: t0,
      );
    }
    expect(await store.readDays('2026-11-28', '2026-11-29'), isEmpty);
  });
  test('a new database records today as the install date', () async {
    final now = DateTime.now();
    final key =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    expect(await store.readSetting(Setting.installDate), key);
  });
  test('settings round-trip and delete', () async {
    await store.writeSetting('x', 'value');
    expect(await store.readSetting('x'), 'value');
    await store.writeSetting('x', null);
    expect(await store.readSetting('x'), isNull);
  });
  test('goal days use each day\'s stored goal', () async {
    await store.save(Goal.parse('20')!);
    await store.upsertMeasuredDay(
      measured('2026-11-27', 900),
      goalMinutes: 15,
      isToday: false,
      now: t0,
    );
    await store.upsertMeasuredDay(
      measured('2026-11-28', 900),
      goalMinutes: 30,
      isToday: false,
      now: t1,
    );
    expect(await store.goalDays(), 1);
  });
  test(
    'v1 database upgrades without losing measured days, goal or unlocks',
    () async {
      final path = '${directory.path}/legacy.db';
      final legacy = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 1),
      );
      await legacy.execute(
        'CREATE TABLE goal (id INTEGER PRIMARY KEY, minutes INTEGER NOT NULL)',
      );
      await legacy.execute(
        'CREATE TABLE usage_days (source_key TEXT NOT NULL, local_date_key TEXT NOT NULL, seconds INTEGER NOT NULL, PRIMARY KEY (source_key, local_date_key))',
      );
      await legacy.execute(
        'CREATE TABLE unlocked_pieces (piece_id TEXT PRIMARY KEY)',
      );
      await legacy.execute(
        "INSERT INTO usage_days VALUES ('a', '2026-11-30', 900)",
      );
      await legacy.execute("INSERT INTO unlocked_pieces VALUES ('seed-1')");
      await legacy.execute('INSERT INTO goal VALUES (1, 42)');
      await legacy.close();
      await store.close();
      store = await LocalStore.open(
        databaseFactory: databaseFactoryFfi,
        path: path,
      );
      final original = (await store.readDays(
        '2026-11-29',
        '2026-12-02',
      )).single;
      expect(original.localDateKey, '2026-11-30');
      expect(original.seconds, 900);
      expect(original.observedAt, isNull);
      expect(original.goalMinutes, 42);
      expect((await store.load())!.minutes, 42);
      expect(await store.readUnlockedPieces(), {'seed-1'});

      await store.upsertMeasuredDay(
        measured('2026-11-30', 720),
        goalMinutes: 42,
        isToday: false,
        now: DateTime.utc(2026, 12, 1),
      );
      final replacement = (await store.readDays(
        '2026-11-29',
        '2026-12-02',
      )).single;
      expect(replacement.seconds, 900);
      expect(replacement.observedAt, isNull);
      expect(await store.readUnlockedPieces(), {'seed-1'});
    },
  );
  test('v3 database upgrades to one combined history', () async {
    final path = '${directory.path}/v3.db';
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 3),
    );
    await legacy.execute(
      'CREATE TABLE goal (id INTEGER PRIMARY KEY CHECK (id = 1), minutes INTEGER NOT NULL)',
    );
    await legacy.execute(
      'CREATE TABLE usage_days (source_key TEXT NOT NULL, local_date_key TEXT NOT NULL, seconds INTEGER NOT NULL, observed_at INTEGER, PRIMARY KEY (source_key, local_date_key))',
    );
    await legacy.execute(
      'CREATE TABLE unlocked_pieces (piece_id TEXT PRIMARY KEY)',
    );
    await legacy.execute(
      'CREATE TABLE reporting_offset (id INTEGER PRIMARY KEY CHECK (id = 1), seconds INTEGER NOT NULL)',
    );
    final smallerObserved = DateTime.utc(2026, 11, 28, 1);
    final largerObserved = DateTime.utc(2026, 11, 28, 2);
    await legacy.execute(
      "INSERT INTO usage_days VALUES ('pkg.a', '2026-11-28', 600, ${smallerObserved.millisecondsSinceEpoch})",
    );
    await legacy.execute(
      "INSERT INTO usage_days VALUES ('platform', '2026-11-28', 900, ${largerObserved.millisecondsSinceEpoch})",
    );
    await legacy.execute(
      "INSERT INTO usage_days VALUES ('platform', '2026-11-29', 300, ${DateTime.utc(2026, 11, 29, 5).millisecondsSinceEpoch})",
    );
    await legacy.execute("INSERT INTO unlocked_pieces VALUES ('seed-1')");
    await legacy.execute('INSERT INTO goal VALUES (1, 20)');
    await legacy.close();
    await store.close();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: path,
    );
    final days = await store.readDays('2026-11-01', '2026-12-01');
    expect(days.map((day) => day.localDateKey), ['2026-11-28', '2026-11-29']);
    expect(days.first.seconds, 900);
    expect(days.first.observedAt, largerObserved);
    expect(days.first.goalMinutes, 20);
    expect(days.last.seconds, 300);
    expect(days.last.goalMinutes, 20);
    expect((await store.readAlbum()).unlockedPieceIds, contains('seed-1'));
    expect(await store.readSetting(Setting.installDate), '2026-11-28');
    expect(await store.readSetting(Setting.onboardingDone), '0');
    expect(await store.totalSeconds(), 1200);
  });
  test('an upgraded album dates pieces it first unlocks on read', () async {
    final path = '${directory.path}/album-v3.db';
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 3),
    );
    await legacy.execute(
      'CREATE TABLE goal (id INTEGER PRIMARY KEY CHECK (id = 1), minutes INTEGER NOT NULL)',
    );
    await legacy.execute(
      'CREATE TABLE usage_days (source_key TEXT NOT NULL, local_date_key TEXT NOT NULL, seconds INTEGER NOT NULL, observed_at INTEGER, PRIMARY KEY (source_key, local_date_key))',
    );
    await legacy.execute(
      'CREATE TABLE unlocked_pieces (piece_id TEXT PRIMARY KEY)',
    );
    await legacy.execute(
      'CREATE TABLE reporting_offset (id INTEGER PRIMARY KEY CHECK (id = 1), seconds INTEGER NOT NULL)',
    );
    await legacy.execute(
      "INSERT INTO usage_days VALUES ('platform', '2026-11-30', 1800, NULL)",
    );
    await legacy.execute("INSERT INTO unlocked_pieces VALUES ('seed-1')");
    await legacy.close();
    await store.close();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: path,
    );
    final album = await store.readAlbum(now: t1);
    expect(album.unlockedPieceIds, {'seed-1', 'seed-2'});
    expect(album.nextThresholdMinutes, 60);
    final upgraded = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(readOnly: true),
    );
    final rows = {
      for (final row in await upgraded.query('unlocked_pieces'))
        row['piece_id'] as String: row['unlocked_at'] as int?,
    };
    await upgraded.close();
    expect(rows, {'seed-1': null, 'seed-2': t1.millisecondsSinceEpoch});
  });
  test('the first read dates a painting it newly completes', () async {
    Future<String> upgraded(String name, List<String> pieces) async {
      final path = '${directory.path}/$name.db';
      final legacy = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 3),
      );
      await legacy.execute(
        'CREATE TABLE goal (id INTEGER PRIMARY KEY CHECK (id = 1), minutes INTEGER NOT NULL)',
      );
      await legacy.execute(
        'CREATE TABLE usage_days (source_key TEXT NOT NULL, local_date_key TEXT NOT NULL, seconds INTEGER NOT NULL, observed_at INTEGER, PRIMARY KEY (source_key, local_date_key))',
      );
      await legacy.execute(
        'CREATE TABLE unlocked_pieces (piece_id TEXT PRIMARY KEY)',
      );
      await legacy.execute(
        'CREATE TABLE reporting_offset (id INTEGER PRIMARY KEY CHECK (id = 1), seconds INTEGER NOT NULL)',
      );
      await legacy.execute(
        "INSERT INTO usage_days VALUES ('platform', '2026-11-30', 3600, NULL)",
      );
      for (final id in pieces) {
        await legacy.execute("INSERT INTO unlocked_pieces VALUES ('$id')");
      }
      await legacy.close();
      return path;
    }

    await store.close();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: await upgraded('first-read-new', []),
    );
    final fresh = await store.readAlbum(now: t1);
    expect(fresh.pictures.first.complete, isTrue);
    expect(fresh.pictures.first.completedAt, t1);

    await store.close();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: await upgraded('first-read-migrated', ['seed-1']),
    );
    final migrated = await store.readAlbum(now: t1);
    expect(migrated.pictures.first.complete, isTrue);
    expect(migrated.pictures.first.completedAt, isNull);
  });
  test(
    'opening a newer database rejects it without changing its contents',
    () async {
      final path = '${directory.path}/newer.db';
      final newer = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 99),
      );
      await newer.execute('CREATE TABLE existing (value INTEGER NOT NULL)');
      await newer.execute('INSERT INTO existing VALUES (42)');
      await newer.close();

      await expectLater(
        LocalStore.open(databaseFactory: databaseFactoryFfi, path: path),
        throwsStateError,
      );
      final original = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      addTearDown(original.close);
      expect(await original.getVersion(), 99);
      expect(await original.query('existing'), [
        {'value': 42},
      ]);
    },
  );
  test('goal survives reopening', () async {
    await store.save(Goal.parse('42')!);
    await store.close();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: '${directory.path}/test.db',
    );
    expect((await store.load())!.minutes, 42);
  });
  test('half-open calendar boundaries stay separate', () async {
    await store.upsertMeasuredDay(
      measured('2026-11-30', 1),
      goalMinutes: 20,
      isToday: false,
      now: t0,
    );
    await store.upsertMeasuredDay(
      measured('2026-12-01', 2),
      goalMinutes: 20,
      isToday: false,
      now: t0,
    );
    expect(
      (await store.readDays('2026-11-30', '2026-12-01')).single.seconds,
      1,
    );
    expect(
      (await store.readDays('2026-12-01', '2026-12-02')).single.seconds,
      2,
    );
  });
  test('reporting date survives midnight and different UTC offsets', () async {
    final windows = [
      DayWindow(
        localDateKey: '2026-11-30',
        startUtc: DateTime.utc(2026, 11, 29, 17),
        endUtc: DateTime.utc(2026, 11, 30, 17),
      ),
      DayWindow(
        localDateKey: '2026-11-30',
        startUtc: DateTime.utc(2026, 11, 30, 8),
        endUtc: DateTime.utc(2026, 12, 1, 8),
      ),
    ];
    for (final window in windows) {
      await store.upsertMeasuredDay(
        measured(window.localDateKey, window.startUtc.day),
        goalMinutes: 20,
        isToday: true,
        now: window.startUtc,
      );
    }
    expect(
      (await store.readDays('2026-11-30', '2026-12-01')).single.seconds,
      30,
    );
    expect(await store.readDays('2026-12-01', '2026-12-02'), isEmpty);
  });
  test('unlock is idempotent', () async {
    await store.unlockPieces({'one', 'two'});
    await store.unlockPieces({'one'});
    expect(await store.readUnlockedPieces(), {'one', 'two'});
  });
  test('album dates each piece with the upsert clock', () async {
    await store.upsertMeasuredDay(
      measured('2026-11-28', 15 * 60),
      goalMinutes: 15,
      isToday: false,
      now: t0,
    );
    final partial = await store.readAlbum();
    expect(partial.pictures.first.revealedCount, 1);
    expect(partial.pictures.first.completedAt, isNull);
    await store.upsertMeasuredDay(
      measured('2026-11-29', 45 * 60),
      goalMinutes: 15,
      isToday: false,
      now: t1,
    );
    final complete = await store.readAlbum();
    expect(complete.pictures.first.complete, isTrue);
    expect(complete.pictures.first.completedAt, t1);
  });
  test('album counts only measured days and keeps unlocks after correction and reopening', () async {
    for (final status in UsageStatus.values.where(
      (s) => s != UsageStatus.measured,
    )) {
      await store.upsertMeasuredDay(
        UsageDay(localDateKey: '2026-01-01', status: status),
        goalMinutes: 15,
        isToday: false,
        now: t0,
      );
    }
    expect((await store.readAlbum()).unlockedPieceIds, isEmpty);
    await store.upsertMeasuredDay(
      measured('2026-01-01', 899),
      goalMinutes: 15,
      isToday: false,
      now: t0,
    );
    expect((await store.readAlbum()).unlockedPieceIds, isEmpty);
    await store.upsertMeasuredDay(
      measured('2026-01-01', 900),
      goalMinutes: 15,
      isToday: false,
      now: t0,
    );
    expect((await store.readAlbum()).pictures.first.revealedCount, 1);
    await store.save(Goal.parse('30')!);
    expect((await store.readAlbum()).pictures.first.revealedCount, 1);
    await store.upsertMeasuredDay(
      measured('2026-01-01', 0),
      goalMinutes: 30,
      isToday: false,
      now: t0,
    );
    await store.close();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: '${directory.path}/test.db',
    );
    expect(await store.readUnlockedPieces(), contains('seed-1'));
    expect((await store.readAlbum()).pictures.first.revealedCount, 1);
  });
  test('usage validation', () {
    for (final status in UsageStatus.values.where(
      (s) => s != UsageStatus.measured,
    )) {
      expect(
        () => UsageDay(localDateKey: '2026-11-30', status: status, seconds: 1),
        throwsArgumentError,
      );
      expect(
        () => UsageDay(
          localDateKey: '2026-11-30',
          status: status,
          goalMinutes: 20,
        ),
        throwsArgumentError,
      );
    }
    expect(
      () => UsageDay(
        localDateKey: '2026-11-30',
        status: UsageStatus.measured,
        seconds: -1,
      ),
      throwsArgumentError,
    );
    expect(
      () => UsageDay(
        localDateKey: '2026-11-30',
        status: UsageStatus.measured,
        goalMinutes: 20,
      ),
      throwsArgumentError,
    );
  });
  test('coordinator serializes refresh and skips incomplete results', () async {
    final source = FakeSource();
    final coordinator = RefreshCoordinator(source: source, store: store);
    final window = DayWindow(
      localDateKey: '2026-11-30',
      startUtc: DateTime.utc(2026, 11, 30),
      endUtc: DateTime.utc(2026, 12, 1),
    );
    final firstObserved = DateTime.utc(2026, 11, 30, 12);
    final secondObserved = DateTime.utc(2026, 12, 1, 0, 1);
    final first = coordinator.refresh(
      window,
      observedAt: firstObserved,
      goalMinutes: 20,
      isToday: true,
    );
    final second = coordinator.refresh(
      window,
      observedAt: secondObserved,
      goalMinutes: 20,
      isToday: true,
    );
    await Future<void>.delayed(Duration.zero);
    expect(source.count, 1);
    source.calls[1].complete(measured(window.localDateKey, 20));
    source.calls[0].complete(measured(window.localDateKey, 100));
    await first;
    await Future<void>.delayed(Duration.zero);
    expect(source.count, 2);
    await second;
    final third = coordinator.refresh(
      window,
      observedAt: secondObserved,
      goalMinutes: 20,
      isToday: true,
    );
    await Future<void>.delayed(Duration.zero);
    source.calls[2].complete(
      UsageDay(localDateKey: window.localDateKey, status: UsageStatus.pending),
    );
    await third;
    final row = (await store.readDays('2026-11-30', '2026-12-01')).single;
    expect(row.seconds, 100);
    expect(row.observedAt, firstObserved);
  });
  test(
    'coordinator returns the merged stored day for a measured refresh',
    () async {
      final window = DayWindow(
        localDateKey: '2026-11-30',
        startUtc: DateTime.utc(2026, 11, 30),
        endUtc: DateTime.utc(2026, 12, 1),
      );
      final storedAt = DateTime.utc(2026, 11, 30, 12);
      await store.upsertMeasuredDay(
        measured('2026-11-30', 1500),
        goalMinutes: 20,
        isToday: true,
        now: storedAt,
      );
      final coordinator = RefreshCoordinator(
        source: StaticSource(measured('2026-11-30', 300)),
        store: store,
      );
      final refreshed = await coordinator.refresh(
        window,
        observedAt: DateTime.utc(2026, 12, 1, 1),
        goalMinutes: 30,
        isToday: false,
      );
      expect(refreshed.seconds, 1500);
      expect(refreshed.observedAt, storedAt);
      expect(refreshed.goalMinutes, 20);
    },
  );
  test(
    'coordinator keeps non-measured statuses without stored minutes',
    () async {
      final window = DayWindow(
        localDateKey: '2026-11-30',
        startUtc: DateTime.utc(2026, 11, 30),
        endUtc: DateTime.utc(2026, 12, 1),
      );
      await store.upsertMeasuredDay(
        measured('2026-11-30', 1500),
        goalMinutes: 20,
        isToday: true,
        now: DateTime.utc(2026, 11, 30, 12),
      );
      for (final status in [
        UsageStatus.pending,
        UsageStatus.permissionMissing,
        UsageStatus.unavailable,
        UsageStatus.readerMissing,
        UsageStatus.reportOnly,
      ]) {
        final coordinator = RefreshCoordinator(
          source: StaticSource(
            UsageDay(localDateKey: '2026-11-30', status: status),
          ),
          store: store,
        );
        final refreshed = await coordinator.refresh(
          window,
          observedAt: DateTime.utc(2026, 11, 30, 13),
          goalMinutes: 20,
          isToday: true,
        );
        expect(refreshed.status, status, reason: '$status');
        expect(refreshed.seconds, isNull, reason: '$status');
      }
    },
  );
}
