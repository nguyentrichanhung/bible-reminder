import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/android_usage_source.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/data/usage_source_factory.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/milestones.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/screens/album_screen.dart';
import 'package:bible_reminder/screens/start_screen.dart';
import 'package:bible_reminder/screens/today_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/format.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:bible_reminder/ui/widgets/milestone_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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

// The journal screen and its copy are rewritten in Task 10.
const rewrittenInTask10 = true;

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
    await store.save(Goal.parse('20')!);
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
    bool withShell = true,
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
    // The store is real I/O, so every write and the first load run outside the
    // fake-async zone; the shell then finds the state already loaded.
    await tester.runAsync(() async {
      await store.writeSetting(Setting.readerPackage, 'reader');
      await store.writeSetting(Setting.installDate, '2020-01-01');
      await store.writeSetting(Setting.onboardingDone, '1');
      await controller.load();
      await tester.pumpWidget(
        withShell
            ? MyApp(controller: controller)
            : MaterialApp(
                theme: editorialTheme,
                home: Scaffold(
                  body: TodayScreen(
                    controller: controller,
                    onEditGoal: () {},
                    onSettings: () {},
                    onChooseApp: () {},
                    onOpenPainting: () {},
                  ),
                ),
              ),
      );
    });
    await settle(tester);
  }

  Future<void> add(DateTime date, int seconds) => store.upsertMeasuredDay(
    UsageDay(
      localDateKey: key(date),
      status: UsageStatus.measured,
      seconds: seconds,
    ),
    goalMinutes: 20,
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

  testWidgets('measured under goal shows 14 / 20 min and 6 min left today', (
    tester,
  ) async {
    await show(tester, FakeSource(UsageStatus.measured, 14 * 60));
    expect(find.text('14 / 20 min'), findsOneWidget);
    expect(find.text(S.leftToday(6)), findsOneWidget);
    expect(find.text(longDate(controller.anchor!)), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      closeTo(0.7, 0.001),
    );
  });

  testWidgets('the title is the serif Today heading', (tester) async {
    await show(tester, FakeSource(UsageStatus.measured, 14 * 60));
    final title = tester.widget<Text>(find.text(S.tabs[0]).first);
    expect(title.style?.fontFamily, 'Newsreader');
    expect(title.style?.fontSize, 30);
  });

  testWidgets('at goal shows Goal reached', (tester) async {
    await show(tester, FakeSource(UsageStatus.measured, 20 * 60));
    expect(find.text('20 / 20 min'), findsOneWidget);
    expect(find.text(S.goalReached), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      1.0,
    );
  });

  testWidgets('over goal shows 10 min over goal', (tester) async {
    await show(tester, FakeSource(UsageStatus.measured, 30 * 60));
    expect(find.text('30 / 20 min'), findsOneWidget);
    expect(find.text(S.overGoal(10)), findsOneWidget);
  });

  for (final entry in [
    (UsageStatus.pending, S.notReady),
    (UsageStatus.unavailable, S.cantMeasure),
    (UsageStatus.reportOnly, S.reportOnly),
  ]) {
    testWidgets('${entry.$1.name} shows its line and no figure', (
      tester,
    ) async {
      await show(tester, FakeSource(entry.$1));
      expect(find.text(entry.$2), findsOneWidget);
      expect(find.textContaining('/ 20 min'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });
  }

  testWidgets('permission missing never shows minutes', (tester) async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('vn.biblereminder/usage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    await show(tester, FakeSource(UsageStatus.permissionMissing));
    expect(find.text(S.allowAccess), findsOneWidget);
    expect(find.textContaining('/ 20 min'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await tester.tap(find.text(S.openSettings));
    await tester.pump();
    expect(calls.single.method, 'openUsageAccessSettings');
  });

  testWidgets('reader missing shows choose app', (tester) async {
    await show(tester, FakeSource(UsageStatus.readerMissing));
    expect(find.text(S.readerMissing), findsOneWidget);
    expect(find.textContaining('/ 20 min'), findsNothing);

    await tester.tap(find.text(S.chooseApp));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderPicker), findsOneWidget);
  });

  testWidgets('unseen milestone notice opens card and marks seen', (
    tester,
  ) async {
    await show(tester, FakeSource(UsageStatus.measured, 20 * 60));
    final unseen = controller.milestones.where((m) => !m.seen).toList();
    expect(unseen, isNotEmpty);
    final notice = '${S.newMilestone} · ${milestoneLabel(unseen.last.code)}';
    expect(find.text(notice), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text(notice));
      for (
        var waits = 0;
        waits < 100 && find.byType(MilestoneCard).evaluate().isEmpty;
        waits++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.byType(MilestoneCard), findsOneWidget);
    expect(find.text(milestoneLabel(unseen.last.code)), findsOneWidget);

    final stored = await tester.runAsync(store.readMilestones);
    expect(stored!.every((milestone) => milestone.seen), isTrue);
  });

  testWidgets('month and year use formatDuration', (tester) async {
    await tester.runAsync(() async {
      await add(DateTime(2026, 1, 5), 3 * 3600);
      await add(DateTime(2026, 3, 1), 3600);
    });
    await show(
      tester,
      FakeSource(UsageStatus.measured, 12 * 60),
      date: DateTime(2026, 3, 2),
    );
    expect(find.text(S.thisMonth), findsOneWidget);
    expect(find.text(S.thisYear), findsOneWidget);
    expect(find.text(formatDuration(4320)), findsOneWidget);
    expect(find.text(formatDuration(15120)), findsOneWidget);
  });

  testWidgets('month and year show 0 min when nothing was measured', (
    tester,
  ) async {
    await show(tester, FakeSource(UsageStatus.permissionMissing));
    expect(find.text(formatDuration(0)), findsNWidgets(2));
  });

  testWidgets('the goal pill opens the goal editor', (tester) async {
    await show(tester, FakeSource(UsageStatus.measured, 12 * 60));
    await tester.tap(find.text(S.goalPill(20)));
    await tester.pumpAndSettle();
    expect(find.byType(GoalPicker), findsOneWidget);
  });

  testWidgets('the painting tile opens the album', (tester) async {
    await show(tester, FakeSource(UsageStatus.measured, 12 * 60));
    expect(
      find.text(S.pieceAway('The Seed', 1, formatDuration(3 * 60))),
      findsOneWidget,
    );
    await tester.tap(
      find.text(S.pieceAway('The Seed', 1, formatDuration(3 * 60))),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TodayScreen), findsNothing);
    expect(find.byType(AlbumScreen), findsOneWidget);
  });

  testWidgets('a complete album shows the all complete line', (tester) async {
    await tester.runAsync(() => add(DateTime(2026, 1, 5), 3000 * 60));
    await show(tester, FakeSource(UsageStatus.measured, 12 * 60));
    expect(find.text(S.allComplete), findsOneWidget);
  });

  testWidgets(
    'today fits a small screen at double text size with 48dp targets',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final semantics = tester.ensureSemantics();

      // The screen alone: the shell's tab bar has its own size budget.
      await show(
        tester,
        FakeSource(UsageStatus.measured, 14 * 60),
        withShell: false,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('14 / 20 min'), findsOneWidget);
      expect(find.bySemanticsLabel(S.settings), findsOneWidget);
      expect(
        tester.getSize(find.bySemanticsLabel(S.settings)),
        const Size(48, 48),
      );
      final pill = find.ancestor(
        of: find.text(S.goalPill(20)),
        matching: find.byType(InkWell),
      );
      expect(tester.getSize(pill.first).height, greaterThanOrEqualTo(48));
      semantics.dispose();
    },
  );

  testWidgets(
    'tab return does not refresh; resume refreshes and discards stale today',
    (tester) async {
      final source = FakeSource(UsageStatus.measured, 12 * 60);
      await show(tester, source);
      expect(source.calls, 7);
      await tester.tap(find.text(S.tabs[1]).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.tabs[0]).last);
      await tester.pumpAndSettle();
      expect(source.calls, 7);
      expect(find.text('12 / 20 min'), findsOneWidget);

      source.status = UsageStatus.pending;
      source.seconds = null;
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await controller.refresh();
      });
      await settle(tester);
      expect(source.calls, 14);
      expect(find.text(S.notReady), findsOneWidget);
      expect(find.text('12 / 20 min'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'shell hands the day list to the journal',
    skip: rewrittenInTask10,
    (tester) async {
      await show(tester, FakeSource(UsageStatus.measured, 720));
      await tester.tap(find.text('Xem biểu đồ'));
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết'), findsOneWidget);
      expect(find.textContaining('12 phút'), findsOneWidget);
    },
  );
}
