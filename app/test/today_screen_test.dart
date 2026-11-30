import 'dart:io';

import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/refresh_coordinator.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/screens/today_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeSource implements UsageSource {
  FakeSource(this.status, [this.seconds]);
  UsageStatus status;
  int? seconds;
  @override
  Future<UsageDay> readDay(DayWindow day) async => UsageDay(
    localDateKey: day.localDateKey,
    status: status,
    seconds: seconds,
  );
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
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> show(
    WidgetTester tester,
    FakeSource source, {
    VoidCallback? journal,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TodayScreen(
            goal: Goal.parse('15')!,
            coordinator: RefreshCoordinator(
              source: source,
              store: store,
              sourceKey: 'test',
            ),
            onEdit: () {},
            onJournal: journal ?? () {},
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
  }

  for (final entry in [
    (12, 'Còn 3 phút', .8),
    (15, 'Đã đạt mục tiêu', 1.0),
    (18, 'Vượt 3 phút', 1.0),
    (0, 'Còn 15 phút', 0.0),
  ]) {
    testWidgets('measured ${entry.$1} minutes', (tester) async {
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
    testWidgets('${entry.$1} has no numeric bar', (tester) async {
      await show(tester, FakeSource(entry.$1));
      expect(find.text(entry.$2), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('0 phút'), findsNothing);
      expect(find.text('Tháng này: chưa có số liệu'), findsOneWidget);
      expect(find.text('Năm nay: chưa có số liệu'), findsOneWidget);
      if (entry.$1 == UsageStatus.permissionMissing) {
        expect(find.text('Mở cài đặt'), findsOneWidget);
      }
    });
  }
  testWidgets('totals mark incomplete history and journal link works', (
    tester,
  ) async {
    var opened = false;
    await show(
      tester,
      FakeSource(UsageStatus.measured, 720),
      journal: () => opened = true,
    );
    final now = DateTime.now();
    expect(
      find.text('Tháng này: 12 phút${now.day == 1 ? '' : ' (chưa đầy đủ)'}'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Năm nay: 12 phút${now.month == 1 && now.day == 1 ? '' : ' (chưa đầy đủ)'}',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Xem biểu đồ'));
    expect(opened, isTrue);
  });

  testWidgets('resumed invalid measurement does not show stored today', (
    tester,
  ) async {
    final source = FakeSource(UsageStatus.measured, 720);
    await show(tester, source);
    expect(find.text('12 phút'), findsOneWidget);
    source.status = UsageStatus.pending;
    source.seconds = null;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Số đo hôm nay chưa sẵn sàng.'), findsOneWidget);
    expect(find.text('12 phút'), findsNothing);
    expect(find.textContaining('12 phút'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
