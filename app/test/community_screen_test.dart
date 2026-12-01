import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/screens/community_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class UnavailableSource implements UsageSource {
  @override
  bool get countsAsMeasurement => false;

  @override
  Future<UsageDay> readDay(DayWindow day) async =>
      UsageDay(localDateKey: day.localDateKey, status: UsageStatus.unavailable);
}

void main() {
  sqfliteFfiInit();
  for (final scale in [1.0, 2.0]) {
    testWidgets('community tab is private at 320 dp and ${scale}x text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late LocalStore store;
      late Directory dir;
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp();
        store = await LocalStore.open(
          databaseFactory: databaseFactoryFfi,
          path: '${dir.path}/test.db',
        );
        await store.saveGoal(Goal.parse('15')!);
        await store.writeSetting(Setting.onboardingDone, '1');
      });
      addTearDown(() async {
        await store.close();
        await dir.delete(recursive: true);
      });
      final controller = AppController(
        store: store,
        sourceFor: (_) => UnavailableSource(),
        platform: TargetPlatform.android,
      );
      await tester.runAsync(() => controller.load());
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: MyApp(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Community'));
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate((widget) => widget is CommunityScreen),
        findsOneWidget,
      );
      expect(
        MediaQuery.textScalerOf(tester.element(find.byType(CommunityScreen)))
            .scale(1),
        scale,
      );
      expect(find.text(S.noPosts), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(S.noPosts)).style?.color,
        Palette.muted,
      );
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join(' ');
      expect(
        texts,
        isNot(
          matches(
            RegExp(r'\d|minutes|goal|piece|share', caseSensitive: false),
          ),
        ),
      );
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
