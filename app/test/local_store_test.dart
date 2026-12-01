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

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late LocalStore store;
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

  test('v1 upgrade preserves legacy dates, values and unlocks until a fresh upsert', () async {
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
    Future<UsageDay> row() async =>
        (await store.readDays('a', '2026-11-29', '2026-12-02')).single;
    final original = await row();
    expect(original.localDateKey, '2026-11-30');
    expect(original.seconds, 900);
    expect(original.observedAt, isNull);
    expect((await store.load())!.minutes, 42);
    expect(await store.readUnlockedPieces(), {'seed-1'});

    final observedAt = DateTime.utc(2026, 12, 1);
    await store.upsertMeasuredDay(
      'a',
      UsageDay(
        localDateKey: original.localDateKey,
        status: UsageStatus.measured,
        seconds: 720,
        observedAt: observedAt,
      ),
    );
    final replacement = await row();
    expect(replacement.localDateKey, original.localDateKey);
    expect(replacement.seconds, 720);
    expect(replacement.observedAt, observedAt);
    expect(await store.readUnlockedPieces(), {'seed-1'});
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
  test(
    'refresh replaces, lower values win, invalid values do not overwrite',
    () async {
      await store.upsertMeasuredDay('a', measured('2026-11-30', 100));
      await store.upsertMeasuredDay('a', measured('2026-11-30', 30));
      for (final status in [
        UsageStatus.permissionMissing,
        UsageStatus.reportOnly,
      ]) {
        await store.upsertMeasuredDay(
          'a',
          UsageDay(localDateKey: '2026-11-30', status: status),
        );
      }
      final days = await store.readDays('a', '2026-11-30', '2026-12-01');
      expect(days.length, 1);
      expect(days.single.seconds, 30);
    },
  );
  test('source and half-open calendar boundaries remain separate', () async {
    await store.upsertMeasuredDay('a', measured('2026-11-30', 1));
    await store.upsertMeasuredDay('a', measured('2026-12-01', 2));
    await store.upsertMeasuredDay('b', measured('2026-11-30', 3));
    expect(
      (await store.readDays('a', '2026-11-30', '2026-12-01')).single.seconds,
      1,
    );
    expect(
      (await store.readDays('b', '2026-11-30', '2026-12-01')).single.seconds,
      3,
    );
    expect(
      (await store.readDays('a', '2026-12-01', '2026-12-02')).single.seconds,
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
        'a',
        measured(window.localDateKey, window.startUtc.day),
      );
    }
    expect(
      (await store.readDays('a', '2026-11-30', '2026-12-01')).single.seconds,
      30,
    );
    expect(await store.readDays('a', '2026-12-01', '2026-12-02'), isEmpty);
  });
  test('unlock is idempotent', () async {
    await store.unlockPieces({'one', 'two'});
    await store.unlockPieces({'one'});
    expect(await store.readUnlockedPieces(), {'one', 'two'});
  });
  test('album counts only measured days and keeps unlocks after correction and reopening', () async {
    for (final status in UsageStatus.values.where(
      (s) => s != UsageStatus.measured,
    )) {
      await store.upsertMeasuredDay(
        'a',
        UsageDay(localDateKey: '2026-01-01', status: status),
      );
    }
    expect((await store.readAlbum('a')).unlockedPieceIds, isEmpty);
    await store.upsertMeasuredDay('b', measured('2026-01-01', 899));
    expect((await store.readAlbum('a')).unlockedPieceIds, isEmpty);
    await store.upsertMeasuredDay('a', measured('2026-01-01', 450));
    await store.upsertMeasuredDay('a', measured('2026-01-02', 450));
    expect((await store.readAlbum('a')).pictures.first.revealedCount, 1);
    await store.save(Goal.parse('30')!);
    expect((await store.readAlbum('a')).pictures.first.revealedCount, 1);
    await store.upsertMeasuredDay('a', measured('2026-01-02', 0));
    await store.close();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: '${directory.path}/test.db',
    );
    expect(await store.readUnlockedPieces(), contains('seed-1'));
    expect((await store.readAlbum('a')).pictures.first.revealedCount, 1);
  });
  test('usage validation', () {
    for (final status in UsageStatus.values.where(
      (s) => s != UsageStatus.measured,
    )) {
      expect(
        () => UsageDay(localDateKey: '2026-11-30', status: status, seconds: 1),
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
      () => UsageDay(localDateKey: '2026-11-30', status: UsageStatus.measured),
      throwsArgumentError,
    );
  });
  test('coordinator serializes refresh and skips incomplete results', () async {
    final source = FakeSource();
    final coordinator = RefreshCoordinator(
      source: source,
      store: store,
      sourceKey: 'a',
    );
    final window = DayWindow(
      localDateKey: '2026-11-30',
      startUtc: DateTime.utc(2026, 11, 30),
      endUtc: DateTime.utc(2026, 12, 1),
    );
    final observedAt = DateTime.utc(2026, 12, 1, 0, 1);
    final first = coordinator.refresh(
      window,
      observedAt: DateTime.utc(2026, 11, 30, 12),
    );
    final second = coordinator.refresh(window, observedAt: observedAt);
    await Future<void>.delayed(Duration.zero);
    expect(source.count, 1);
    source.calls[1].complete(measured(window.localDateKey, 20));
    source.calls[0].complete(measured(window.localDateKey, 100));
    await first;
    await Future<void>.delayed(Duration.zero);
    expect(source.count, 2);
    await second;
    final third = coordinator.refresh(window, observedAt: observedAt);
    await Future<void>.delayed(Duration.zero);
    source.calls[2].complete(
      UsageDay(localDateKey: window.localDateKey, status: UsageStatus.pending),
    );
    await third;
    final row = (await store.readDays('a', '2026-11-30', '2026-12-01')).single;
    expect(row.seconds, 20);
    expect(row.observedAt, observedAt);
  });
}
