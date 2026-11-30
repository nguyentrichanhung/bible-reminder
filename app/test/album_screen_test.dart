import 'dart:io';

import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MeasuredSource implements UsageSource {
  @override
  Future<UsageDay> readDay(DayWindow day) async => UsageDay(
    localDateKey: day.localDateKey,
    status: UsageStatus.measured,
    seconds: 450,
  );
}

void main() {
  sqfliteFfiInit();
  testWidgets(
    'album shows cumulative stored data and persists unlock at 320 dp',
    (tester) async {
      late Directory dir;
      late LocalStore store;
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp();
        store = await LocalStore.open(
          databaseFactory: databaseFactoryFfi,
          path: '${dir.path}/test.db',
        );
        await store.save(Goal.parse('15')!);
        await store.upsertMeasuredDay(
          'platform',
          UsageDay(
            localDateKey: '2025-12-31',
            status: UsageStatus.measured,
            seconds: 450,
          ),
        );
      });
      addTearDown(() async {
        await store.close();
        await dir.delete(recursive: true);
      });
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late Future<void> refresh;
      await tester.pumpWidget(
        MyApp(
          store: store,
          usageSource: MeasuredSource(),
          clock: () => DateTime(2026),
          onRefreshStarted: (f) => refresh = f,
        ),
      );
      await tester.runAsync(() => refresh);
      await tester.pump();
      await tester.tap(find.text('Bộ tranh'));
      await tester.pumpAndSettle();
      expect(find.text('Hạt giống'), findsOneWidget);
      expect(find.text('Đã mở 1/3 mảnh'), findsOneWidget);
      expect(find.text('Mốc tiếp theo: 30 phút'), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
      expect(tester.takeException(), isNull);
      final unlocked = await tester.runAsync(store.readUnlockedPieces);
      expect(unlocked, contains('seed-1'));
    },
  );
}
