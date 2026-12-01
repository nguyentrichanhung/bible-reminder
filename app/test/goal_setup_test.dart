import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/screens/journal_screen.dart';
import 'package:bible_reminder/screens/today_screen.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Task 8 replaces this file with start_screen_test.dart, which carries these
// cases over to the new onboarding.
const rewrittenInTask8 = true;

class UnavailableSource implements UsageSource {
  @override
  bool get countsAsMeasurement => false;

  @override
  Future<UsageDay> readDay(DayWindow day) async =>
      UsageDay(localDateKey: day.localDateKey, status: UsageStatus.unavailable);
}

Future<LocalStore> openStore() async {
  sqfliteFfiInit();
  final dir = await Directory.systemTemp.createTemp();
  final store = await LocalStore.open(
    databaseFactory: databaseFactoryFfi,
    path: '${dir.path}/test.db',
  );
  addTearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });
  return store;
}

MyApp appFor(LocalStore store) => MyApp(
  controller: AppController(
    store: store,
    sourceFor: (_) => UnavailableSource(),
    platform: TargetPlatform.android,
  ),
);

void main() {
  test('Goal.parse accepts only integers from 1 to 180', () {
    expect(Goal.parse('1')?.minutes, 1);
    expect(Goal.parse('180')?.minutes, 180);
    for (final value in ['', '0', '181', '1.5', '-1', 'abc']) {
      expect(Goal.parse(value), isNull, reason: value);
    }
  });

  testWidgets(
    'first launch saves only on confirmation and switches tabs',
    skip: rewrittenInTask8,
    (tester) async {
      final store = await openStore();
      await tester.pumpWidget(appFor(store));
      await tester.pumpAndSettle();
      expect(await store.loadGoal(), isNull);
      expect(find.text('Tiếp tục'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '25');
      expect(await store.loadGoal(), isNull);
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect((await store.loadGoal())?.minutes, 25);
      for (final label in ['Hôm nay', 'Nhật ký', 'Bộ tranh', 'Trang chung']) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(
          find.text(
            label == 'Hôm nay'
                ? 'Mục tiêu: 25 phút'
                : label == 'Nhật ký'
                ? 'Chi tiết'
                : label == 'Bộ tranh'
                ? 'The Seed'
                : 'Chưa có bài đăng',
          ),
          findsOneWidget,
        );
      }
    },
  );

  // Shell behaviour, not onboarding copy: stays live after Task 8.
  testWidgets('selected navigation indicator renders in monochrome', (
    tester,
  ) async {
    late LocalStore store;
    await tester.runAsync(() async {
      store = await openStore();
      await store.saveGoal(Goal.parse('30')!);
      await store.writeSetting(Setting.onboardingDone, '1');
    });
    final controller = AppController(
      store: store,
      sourceFor: (_) => UnavailableSource(),
      platform: TargetPlatform.android,
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(MyApp(controller: controller));
      await controller.load();
    });
    await tester.pumpAndSettle();

    void expectIndicatorIsMonochrome(int index) {
      final indicator = find.byType(NavigationIndicator).at(index);
      final ink = tester.widget<Ink>(
        find.descendant(of: indicator, matching: find.byType(Ink)),
      );
      final color = (ink.decoration! as ShapeDecoration).color!;
      expect(color.r, color.g);
      expect(color.g, color.b);
    }

    expectIndicatorIsMonochrome(0);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(find.byType(TodayScreen), findsOneWidget);

    await tester.tap(find.text(S.tabs[1]).last);
    await tester.pumpAndSettle();

    expectIndicatorIsMonochrome(1);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(find.byType(TodayScreen), findsNothing);
    expect(find.byType(JournalScreen), findsOneWidget);
  });

  testWidgets('invalid input reports error and does not save', (tester) async {
    final store = await openStore();
    await tester.pumpWidget(appFor(store));
    await tester.pumpAndSettle();
    for (final value in ['', '0', '181', '1.5']) {
      await tester.enterText(find.byType(TextField), value);
      await tester.tap(find.text('Tiếp tục'));
      await tester.pump();
      expect(find.text('Vui lòng nhập số phút từ 1 đến 180.'), findsOneWidget);
      expect(await store.loadGoal(), isNull);
    }
  }, skip: rewrittenInTask8);

  testWidgets(
    'stepper announces the action and stops at boundaries',
    skip: rewrittenInTask8,
    (tester) async {
      final semantics = tester.ensureSemantics();
      final store = await openStore();
      await tester.pumpWidget(appFor(store));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Giảm một phút'), findsOneWidget);
      expect(find.bySemanticsLabel('Tăng một phút'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1');
      await tester.tap(find.text('−'));
      await tester.pump();
      expect(find.text('1'), findsOneWidget);
      await tester.tap(find.text('+'));
      await tester.pump();
      expect(find.text('2'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '180');
      await tester.tap(find.text('+'));
      await tester.pump();
      expect(find.text('180'), findsOneWidget);
      await tester.tap(find.text('−'));
      await tester.pump();
      expect(find.text('179'), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets(
    'existing goal skips setup; cancelling edit preserves it',
    skip: rewrittenInTask8,
    (tester) async {
      final store = await openStore();
      await store.saveGoal(Goal.parse('30')!);
      await store.writeSetting(Setting.onboardingDone, '1');
      await tester.pumpWidget(appFor(store));
      await tester.pumpAndSettle();
      expect(find.text('Mục tiêu: 30 phút'), findsOneWidget);
      expect(find.text('Tiếp tục'), findsNothing);
      await tester.tap(find.text('Sửa mục tiêu'));
      await tester.pumpAndSettle();
      expect(find.text('30'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '40');
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect((await store.loadGoal())?.minutes, 30);
      expect(find.text('Mục tiêu: 30 phút'), findsOneWidget);
    },
  );
}
