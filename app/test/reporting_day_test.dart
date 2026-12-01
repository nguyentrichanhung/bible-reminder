import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class SessionSource implements UsageSource {
  final session = DateTime.utc(2026, 11, 30, 22);
  final measuredWindows = <DayWindow>[];

  @override
  bool get countsAsMeasurement => true;

  @override
  Future<UsageDay> readDay(DayWindow day) async {
    final includesSession =
        !session.isBefore(day.startUtc) && session.isBefore(day.endUtc);
    if (includesSession) measuredWindows.add(day);
    return UsageDay(
      localDateKey: day.localDateKey,
      status: includesSession ? UsageStatus.measured : UsageStatus.pending,
      seconds: includesSession ? 300 : null,
    );
  }
}

void main() {
  sqfliteFfiInit();

  testWidgets(
    'changing device zone after reopening does not count a session twice',
    (tester) async {
      late Directory dir;
      late LocalStore store;
      Future<LocalStore> open() => LocalStore.open(
        databaseFactory: databaseFactoryFfi,
        path: '${dir.path}/test.db',
      );
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp();
        store = await open();
        await store.saveGoal(Goal.parse('20')!);
        await store.writeSetting(Setting.readerPackage, 'reader');
        await store.writeSetting(Setting.installDate, '2026-11-30');
      });
      addTearDown(() async {
        await store.close();
        await dir.delete(recursive: true);
      });
      final source = SessionSource();
      Future<void> launch(Duration offset) async {
        final controller = AppController(
          store: store,
          sourceFor: (_) => source,
          clock: () => DateTime.utc(2026, 11, 30, 23),
          deviceOffset: () => offset,
          platform: TargetPlatform.android,
        );
        await tester.runAsync(() async {
          await tester.pumpWidget(MyApp(controller: controller));
          await controller.load();
        });
        await tester.pump();
      }

      await launch(Duration.zero);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await store.close();
        store = await open();
      });
      await launch(const Duration(hours: 7));

      final rows = await tester.runAsync(
        () => store.readDays('2026-11-29', '2026-12-02'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      expect(rows!.map((row) => row.localDateKey), ['2026-11-30']);
      expect(rows.single.seconds, 300);
      expect(source.measuredWindows, hasLength(2));
      for (final window in source.measuredWindows) {
        expect(window.startUtc, DateTime.utc(2026, 11, 30));
        expect(window.endUtc, DateTime.utc(2026, 12, 1));
      }
    },
  );
}
