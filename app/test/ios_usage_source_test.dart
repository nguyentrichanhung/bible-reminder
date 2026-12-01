import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/ios_usage_source.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/data/usage_source_factory.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class ReportOnlySource implements UsageSource {
  @override
  bool get countsAsMeasurement => false;
  @override
  Future<UsageDay> readDay(DayWindow day) async =>
      UsageDay(localDateKey: day.localDateKey, status: UsageStatus.reportOnly);
}

void main() {
  sqfliteFfiInit();

  test('iOS factory selects the explicit unverified boundary', () async {
    final source = createUsageSource(
      platform: TargetPlatform.iOS,
      readerPackage: 'reader',
    );
    expect(source, isA<IOSUsageSource>());
    expect(source.countsAsMeasurement, isFalse);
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

  test('non-measured statuses cannot carry zero seconds', () {
    for (final status in UsageStatus.values.where(
      (s) => s != UsageStatus.measured,
    )) {
      expect(
        () => UsageDay(localDateKey: '2026-01-01', status: status, seconds: 0),
        throwsArgumentError,
      );
    }
  });

  for (final reportOnly in [false, true]) {
    testWidgets(
      reportOnly
          ? 'report-only path remains non-measured'
          : 'iOS selected path remains unavailable',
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
          await store.writeSetting(Setting.onboardingDone, '1');
          await store.writeSetting(Setting.installDate, '2025-01-01');
        });
        addTearDown(() async {
          await store.close();
          await dir.delete(recursive: true);
        });
        final source = reportOnly
            ? ReportOnlySource()
            : createUsageSource(
                platform: TargetPlatform.iOS,
                readerPackage: 'reader',
              );
        final controller = AppController(
          store: store,
          sourceFor: (_) => source,
          clock: () => DateTime(2026),
          platform: TargetPlatform.iOS,
        );
        await tester.runAsync(() async {
          await tester.pumpWidget(MyApp(controller: controller));
          await controller.load();
        });
        await tester.pump();
        expect(
          find.text(
            reportOnly
                ? 'Số liệu chỉ có trong báo cáo trên iPhone.'
                : 'Môi trường này không thể đo.',
          ),
          findsOneWidget,
        );
        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(find.text('0 phút'), findsNothing);
        expect(
          find.text('Tháng này (tính đến hôm nay): 0 min'),
          findsOneWidget,
        );
        expect(find.text('Năm nay (tính đến hôm nay): 0 min'), findsOneWidget);
        await tester.tap(find.text('Xem biểu đồ'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            reportOnly
                ? 'Số liệu chỉ có trong báo cáo Apple Screen Time.'
                : '1/1/2026: Không thể đo.',
          ),
          findsOneWidget,
        );
        expect(find.text('0 phút'), findsNothing);
        await tester.tap(find.text('Album'));
        await tester.pumpAndSettle();
        expect(find.text('Đã mở 0/3 mảnh'), findsWidgets);
        expect(
          find.text(
            'Bộ tranh không thể tích lũy phút trên iPhone vì số liệu chỉ có trong báo cáo Apple Screen Time.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Mốc tiếp theo:'), findsNothing);
        expect(find.text('0 phút'), findsNothing);
        expect(await tester.runAsync(store.readUnlockedPieces), isEmpty);
        expect(
          await tester.runAsync(
            () => store.readDays('2026-01-01', '2026-01-02'),
          ),
          isEmpty,
        );
      },
    );
  }
}
