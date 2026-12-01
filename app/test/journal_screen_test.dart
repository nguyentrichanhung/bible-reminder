import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bible_reminder/domain/journal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/screens/journal_screen.dart';

UsageDay measured(String date, int seconds) => UsageDay(
  localDateKey: date,
  status: UsageStatus.measured,
  seconds: seconds,
  observedAt: DateTime.utc(2024, 3, 1),
);

void main() {
  test('calendar periods and missing versus measured zero', () {
    final days = [
      measured('2024-02-27', 0),
      measured('2024-02-28', 120),
      UsageDay(localDateKey: '2024-02-29', status: UsageStatus.reportOnly),
    ];
    final week = Journal.build(JournalPeriod.day, DateTime(2024, 2, 29), days);
    expect(week.length, 7);
    expect(week.first.fullLabel, '23/2/2024');
    expect(week[4].seconds, 0);
    expect(week[4].measuredDays, 1);
    expect(week[4].missingDays, 0);
    expect(week[6].seconds, isNull);
    expect(week[6].measuredDays, 0);
    expect(week[6].missingDays, 1);
    for (final entry in <DateTime, int>{
      DateTime(2023, 2, 15): 28,
      DateTime(2024, 2, 15): 29,
      DateTime(2024, 4, 15): 30,
      DateTime(2024, 5, 15): 31,
    }.entries) {
      expect(
        Journal.build(JournalPeriod.month, entry.key, []).length,
        entry.value,
      );
    }
    final year = Journal.build(JournalPeriod.year, DateTime(2024, 2, 29), days);
    expect(year.length, 12);
    expect(year[1].seconds, 120);
    expect(year[1].measuredDays, 2);
    expect(year[1].missingDays, 27);
    expect(year[1].fullLabel, 'Tháng 2/2024');
    expect(year[2].seconds, isNull);
  });

  testWidgets('full month and partial month disclose completeness', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final january = [
      for (var day = 1; day <= 31; day++)
        measured('2024-01-${day.toString().padLeft(2, '0')}', 60),
    ];
    final buckets = Journal.build(JournalPeriod.year, DateTime(2024, 2, 29), [
      ...january,
      measured('2024-02-28', 120),
    ]);
    expect(buckets.first.measuredDays, 31);
    expect(buckets.first.missingDays, 0);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JournalScreen(
            anchor: DateTime(2024, 2, 29),
            days: [...january, measured('2024-02-28', 120)],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Năm'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Tháng 1/2024: 31 phút'), findsOneWidget);
    expect(find.text('31 phút'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Tháng 2/2024: 2 phút · thiếu 28 ngày'),
      findsOneWidget,
    );
    expect(find.text('2 phút · thiếu 28 ngày'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets(
    'chart, table, elapsed total and accessible labels at 320 with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(1.5),
            ),
            child: Scaffold(
              body: JournalScreen(
                anchor: DateTime(2024, 2, 29),
                days: [measured('2024-02-28', 120), measured('2024-02-29', 0)],
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('tính đến hôm nay'), findsOneWidget);
      expect(find.textContaining('thiếu 5 ngày'), findsOneWidget);
      expect(find.bySemanticsLabel('28/2/2024: 2 phút'), findsOneWidget);
      expect(find.bySemanticsLabel('29/2/2024: 0 phút'), findsOneWidget);
      expect(
        find.bySemanticsLabel('27/2/2024: chưa có dữ liệu'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('28/2/2024'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('28/2/2024'), findsOneWidget);
      expect(find.text('2 phút'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Ngày'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Tháng'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('29/2/2024: 0 phút'), findsOneWidget);
      await tester.tap(find.text('Năm'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Tháng 2/2024: 2 phút · thiếu 27 ngày'),
        findsOneWidget,
      );
      expect(find.text('2 phút · thiếu 27 ngày'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
}
