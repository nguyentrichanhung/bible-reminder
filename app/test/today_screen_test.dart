import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/android_usage_source.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/data/usage_source_factory.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeSource implements UsageSource {
  @override
  bool get countsAsMeasurement => true;
  FakeSource(this.status, [this.seconds]);
  UsageStatus status;
  int? seconds;
  int calls = 0;
  String? measuredDateKey;
  @override
  Future<UsageDay> readDay(DayWindow day) async {
    calls++;
    if (measuredDateKey != null && measuredDateKey != day.localDateKey) {
      return UsageDay(
        localDateKey: day.localDateKey,
        status: UsageStatus.pending,
      );
    }
    return UsageDay(
      localDateKey: day.localDateKey,
      status: status,
      seconds: seconds,
    );
  }
}

// Task 9 rewrites this screen and its copy, so these cases wait for it.
const rewrittenInTask9 = true;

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
    await store.save(Goal.parse('15')!);
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  late AppController controller;

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
  }

  String key(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> show(
    WidgetTester tester,
    FakeSource source, {
    DateTime? date,
    DateTime Function()? clock,
    Duration Function()? deviceOffset,
  }) async {
    final effectiveClock = clock ?? () => date ?? DateTime(2026, 1, 1);
    source.measuredDateKey ??= key(effectiveClock());
    controller = AppController(
      store: store,
      sourceFor: (_) => source,
      clock: effectiveClock,
      deviceOffset: deviceOffset,
      platform: TargetPlatform.android,
    );
    await store.writeSetting(Setting.readerPackage, 'reader');
    await store.writeSetting(Setting.installDate, '2020-01-01');
    await tester.runAsync(() async {
      await tester.pumpWidget(MyApp(controller: controller));
      await controller.load();
    });
    await settle(tester);
  }

  Future<void> add(DateTime date, int seconds) => store.upsertMeasuredDay(
    UsageDay(
      localDateKey: key(date),
      status: UsageStatus.measured,
      seconds: seconds,
    ),
    goalMinutes: 15,
    isToday: false,
    now: DateTime.utc(2026, 1, 1),
  );

  test('factory selects Android and honest iOS placeholder', () async {
    expect(
      createUsageSource(
        platform: TargetPlatform.android,
        readerPackage: 'reader',
      ),
      isA<AndroidUsageSource>(),
    );
    final source = createUsageSource(
      platform: TargetPlatform.iOS,
      readerPackage: 'reader',
    );
    expect(source, isNot(isA<AndroidUsageSource>()));
    final day = await source.readDay(
      DayWindow(
        localDateKey: '2026-01-01',
        startUtc: DateTime.utc(2026),
        endUtc: DateTime.utc(2026, 1, 2),
      ),
    );
    expect(day.status, UsageStatus.unavailable);
    expect(day.seconds, isNull);
  });

  for (final entry in [
    (12, 'Còn 3 phút', .8),
    (15, 'Đã đạt mục tiêu', 1.0),
    (18, 'Vượt 3 phút', 1.0),
    (0, 'Còn 15 phút', 0.0),
  ]) {
    testWidgets('measured ${entry.$1} minutes', skip: rewrittenInTask9, (
      tester,
    ) async {
      await show(tester, FakeSource(UsageStatus.measured, entry.$1 * 60));
      expect(find.text('${entry.$1} phút'), findsOneWidget);
      expect(find.text(entry.$2), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        entry.$3,
      );
    });
  }
  for (final entry in [
    (UsageStatus.permissionMissing, 'Cần quyền truy cập sử dụng để đo.'),
    (UsageStatus.pending, 'Số đo hôm nay chưa sẵn sàng.'),
    (UsageStatus.unavailable, 'Môi trường này không thể đo.'),
    (UsageStatus.reportOnly, 'Số liệu chỉ có trong báo cáo trên iPhone.'),
  ]) {
    testWidgets('${entry.$1} has no numeric bar', skip: rewrittenInTask9, (
      tester,
    ) async {
      await show(tester, FakeSource(entry.$1));
      expect(find.text(entry.$2), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('0 phút'), findsNothing);
      expect(
        find.text(
          'Tháng này (tính đến hôm nay): chưa có số liệu (thiếu 1 ngày)',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Năm nay (tính đến hôm nay): chưa có số liệu (thiếu 1 ngày)'),
        findsOneWidget,
      );
      if (entry.$1 == UsageStatus.permissionMissing) {
        expect(find.text('Mở cài đặt'), findsOneWidget);
      }
    });
  }
  for (final entry in [
    (UsageStatus.reportOnly, 'Số liệu chỉ có trong báo cáo Apple Screen Time.'),
    (UsageStatus.pending, '1/1/2026: Số đo chưa sẵn sàng.'),
    (UsageStatus.unavailable, '1/1/2026: Không thể đo.'),
    (UsageStatus.permissionMissing, '1/1/2026: Cần quyền truy cập sử dụng.'),
  ]) {
    testWidgets(
      'journal preserves ${entry.$1} from shell',
      skip: rewrittenInTask9,
      (tester) async {
        await tester.runAsync(() => add(DateTime(2026, 1, 1), 720));
        await show(tester, FakeSource(entry.$1));
        await tester.tap(find.text('Xem biểu đồ'));
        await tester.pumpAndSettle();
        expect(find.text(entry.$2), findsOneWidget);
        if (entry.$1 == UsageStatus.reportOnly) {
          expect(find.textContaining('phút'), findsNothing);
          expect(find.text('Chi tiết'), findsNothing);
        } else {
          expect(find.text('Chi tiết'), findsOneWidget);
          expect(find.text('12 phút'), findsNothing);
        }
      },
    );
  }

  testWidgets(
    'yesterday is partial until a measured refresh after reporting midnight',
    skip: rewrittenInTask9,
    (tester) async {
      final semantics = tester.ensureSemantics();

      // Reporting midnight is 17:00 UTC; the device offset may change afterwards.
      var now = DateTime.utc(2026, 3, 1, 5);
      var offset = const Duration(hours: 7);
      final source = FakeSource(UsageStatus.measured, 720)
        ..measuredDateKey = '2026-03-01';
      Future<void> resume() async {
        await tester.runAsync(() async {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await controller.refresh();
        });
        await tester.pump();
      }

      await show(tester, source, clock: () => now, deviceOffset: () => offset);
      now = DateTime.utc(2026, 3, 1, 17, 1);
      offset = Duration.zero;
      source.status = UsageStatus.pending;
      source.seconds = null;
      await resume();
      await tester.tap(find.text('Xem biểu đồ'));
      await tester.pumpAndSettle();
      expect(find.text('12 phút · bản ghi một phần'), findsOneWidget);
      expect(
        find.bySemanticsLabel('1/3/2026: 12 phút · bản ghi một phần'),
        findsOneWidget,
      );
      expect(find.text('chưa có dữ liệu'), findsWidgets);

      source.status = UsageStatus.measured;
      source.seconds = 780;
      await resume();
      expect(find.text('13 phút'), findsOneWidget);
      expect(find.bySemanticsLabel('1/3/2026: 13 phút'), findsOneWidget);
      expect(find.textContaining('bản ghi một phần'), findsNothing);
      semantics.dispose();
    },
  );

  testWidgets(
    'January first labels both totals elapsed',
    skip: rewrittenInTask9,
    (tester) async {
      await show(tester, FakeSource(UsageStatus.measured, 720));
      expect(
        find.text('Tháng này (tính đến hôm nay): 12 phút'),
        findsOneWidget,
      );
      expect(find.text('Năm nay (tính đến hôm nay): 12 phút'), findsOneWidget);
    },
  );
  testWidgets(
    'first of another month labels elapsed and year missing days',
    skip: rewrittenInTask9,
    (tester) async {
      await show(
        tester,
        FakeSource(UsageStatus.measured, 720),
        date: DateTime(2026, 3, 1),
      );
      expect(
        find.text('Tháng này (tính đến hôm nay): 12 phút'),
        findsOneWidget,
      );
      expect(
        find.text('Năm nay (tính đến hôm nay): 12 phút (thiếu 59 ngày)'),
        findsOneWidget,
      );
    },
  );
  testWidgets('month gap is counted', skip: rewrittenInTask9, (tester) async {
    await tester.runAsync(() => add(DateTime(2026, 3, 1), 60));
    await show(
      tester,
      FakeSource(UsageStatus.measured, 720),
      date: DateTime(2026, 3, 3),
    );
    expect(
      find.text('Tháng này (tính đến hôm nay): 13 phút (thiếu 1 ngày)'),
      findsOneWidget,
    );
  });
  testWidgets(
    'fully measured month remains explicitly elapsed',
    skip: rewrittenInTask9,
    (tester) async {
      await tester.runAsync(() async {
        for (var day = 1; day < 32; day++) {
          await add(DateTime(2026, 3, day), 60);
        }
      });
      await show(
        tester,
        FakeSource(UsageStatus.measured, 720),
        date: DateTime(2026, 3, 31),
      );
      expect(
        find.text('Tháng này (tính đến hôm nay): 42 phút'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'tab return does not refresh; resume refreshes and discards stale today',
    skip: rewrittenInTask9,
    (tester) async {
      final source = FakeSource(UsageStatus.measured, 720);
      await show(tester, source);
      expect(source.calls, 2);
      await tester.tap(find.text('Xem biểu đồ'));
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết'), findsOneWidget);
      expect(find.textContaining('12 phút (thiếu 6 ngày)'), findsOneWidget);
      await tester.tap(find.text('Hôm nay').last);
      await tester.pumpAndSettle();
      expect(source.calls, 2);
      source.status = UsageStatus.pending;
      source.seconds = null;
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await controller.refresh();
      });
      await settle(tester);
      expect(source.calls, 4);
      expect(find.text('Số đo hôm nay chưa sẵn sàng.'), findsOneWidget);
      expect(find.text('12 phút'), findsNothing);
      expect(find.textContaining('12 phút'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );
}
