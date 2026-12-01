import 'dart:async';
import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/android_usage_source.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/data/usage_source_factory.dart';
import 'package:bible_reminder/domain/album.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/milestones.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/screens/journal_screen.dart';
import 'package:bible_reminder/screens/painting_screen.dart';
import 'package:bible_reminder/screens/start_screen.dart';
import 'package:bible_reminder/screens/today_screen.dart';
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

/// Delays `markMilestonesSeen` so a test can see what happens while the write
/// is still in flight.
class GatedMarkStore implements LocalStore {
  GatedMarkStore(this._inner);

  final LocalStore _inner;
  Completer<void>? markGate;
  int markCalls = 0;
  Set<String>? marked;

  @override
  Future<void> markMilestonesSeen(Set<String> codes) async {
    markCalls++;
    final gate = markGate;
    if (gate != null) await gate.future;
    await _inner.markMilestonesSeen(codes);
    marked = codes;
  }

  @override
  Future<void> close() => _inner.close();
  @override
  Future<Goal?> loadGoal() => _inner.loadGoal();
  @override
  Future<void> saveReader({
    required String package,
    required String label,
    required DateTime since,
  }) => _inner.saveReader(package: package, label: label, since: since);
  @override
  Future<void> saveGoal(Goal goal) => _inner.saveGoal(goal);
  @override
  Future<String?> readSetting(String key) => _inner.readSetting(key);
  @override
  Future<void> writeSetting(String key, String? value) =>
      _inner.writeSetting(key, value);
  @override
  Future<Duration> reportingOffset(Duration deviceOffset) =>
      _inner.reportingOffset(deviceOffset);
  @override
  Future<UsageDay> upsertMeasuredDay(
    UsageDay day, {
    required int goalMinutes,
    required bool isToday,
    required DateTime now,
  }) => _inner.upsertMeasuredDay(
    day,
    goalMinutes: goalMinutes,
    isToday: isToday,
    now: now,
  );
  @override
  Future<Album> readAlbum({DateTime? now}) => _inner.readAlbum(now: now);
  @override
  Future<int> totalSeconds() => _inner.totalSeconds();
  @override
  Future<int> goalDays() => _inner.goalDays();
  @override
  Future<List<Milestone>> readMilestones() => _inner.readMilestones();
  @override
  Future<List<UsageDay>> readDays(String fromDateKey, String untilDateKey) =>
      _inner.readDays(fromDateKey, untilDateKey);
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
    await store.saveGoal(Goal.parse('20')!);
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  late AppController controller;

  final figure = find.byKey(const ValueKey('today-minutes'));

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
    LocalStore Function(LocalStore)? wrapStore,
  }) async {
    final effectiveClock = clock ?? () => date ?? DateTime(2026, 1, 1);
    source.measuredDateKey ??= key(effectiveClock());
    controller = AppController(
      store: wrapStore?.call(store) ?? store,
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
      await tester.pumpWidget(MyApp(controller: controller));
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
    expect(figure, findsOneWidget);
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
      expect(figure, findsNothing);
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
    expect(figure, findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await tester.tap(find.text(S.openSettings));
    await tester.pump();
    expect(calls.single.method, 'openUsageAccessSettings');
  });

  testWidgets('reader missing opens the picker and back changes nothing', (
    tester,
  ) async {
    await show(tester, FakeSource(UsageStatus.readerMissing));
    expect(find.text(S.readerMissing), findsOneWidget);
    expect(figure, findsNothing);

    await tester.tap(find.text(S.chooseApp));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderPicker), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderPicker), findsNothing);
    expect(find.byType(TodayScreen), findsOneWidget);
    expect(controller.readerPackage, 'reader');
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

  testWidgets('the card is shown before the codes are marked seen', (
    tester,
  ) async {
    final gated = GatedMarkStore(store);
    await show(
      tester,
      FakeSource(UsageStatus.measured, 20 * 60),
      wrapStore: (_) => gated,
    );
    final unseen = controller.milestones.where((m) => !m.seen);
    final codes = {for (final milestone in unseen) milestone.code};
    expect(codes, isNotEmpty);
    final notice = '${S.newMilestone} · ${milestoneLabel(unseen.last.code)}';
    gated.markGate = Completer<void>();

    await tester.tap(find.text(notice));
    expect(gated.markCalls, 0);
    // The route is built on the frame after the navigator is updated.
    await tester.pump();
    expect(find.byType(MilestoneCard), findsNothing);
    expect(gated.markCalls, 0);
    // The card's first frame draws it, and only then does the write begin.
    await tester.pump();
    expect(find.byType(MilestoneCard), findsOneWidget);
    expect(gated.markCalls, 1);
    await tester.pump(const Duration(milliseconds: 400));
    expect(gated.marked, isNull);

    // Leaving Today while the write is still pending must not lose the tap.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.tabs[1]).last);
    await tester.pumpAndSettle();
    expect(find.byType(TodayScreen), findsNothing);

    await tester.runAsync(() async {
      gated.markGate!.complete();
      for (var waits = 0; waits < 100 && gated.marked == null; waits++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(gated.marked, codes);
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

  testWidgets('month and year show no data when nothing was measured', (
    tester,
  ) async {
    await show(tester, FakeSource(UsageStatus.permissionMissing));
    expect(find.text(S.noData), findsNWidgets(2));
  });

  testWidgets('a measured zero still reads 0 min', (tester) async {
    await show(tester, FakeSource(UsageStatus.measured, 0));
    expect(find.text(formatDuration(0)), findsNWidgets(2));
  });

  testWidgets(
    'a stored today still counts without access, but shows no figure',
    (tester) async {
      await tester.runAsync(() => add(DateTime(2026, 1, 1), 2280));
      await show(tester, FakeSource(UsageStatus.permissionMissing));

      expect(controller.today!.status, UsageStatus.permissionMissing);
      expect(controller.monthSeconds, 2280);
      expect(controller.yearSeconds, 2280);
      expect(find.text(formatDuration(2280)), findsNWidgets(2));
      expect(figure, findsNothing);
      // R27: the journal keeps today's stored minutes.
      final journalToday = controller.days.last;
      expect(journalToday.status, UsageStatus.measured);
      expect(journalToday.seconds, 2280);
    },
  );

  testWidgets('the goal pill opens the goal editor', (tester) async {
    await show(tester, FakeSource(UsageStatus.measured, 12 * 60));
    await tester.tap(find.text(S.goalPill(20)));
    await tester.pumpAndSettle();
    expect(find.byType(GoalPicker), findsOneWidget);
  });

  testWidgets('the painting tile opens the painting page', (tester) async {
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
    expect(find.byType(PaintingScreen), findsOneWidget);
  });

  testWidgets('a complete album shows the all complete line', (tester) async {
    await tester.runAsync(() => add(DateTime(2026, 1, 5), 3000 * 60));
    await show(tester, FakeSource(UsageStatus.measured, 12 * 60));
    expect(find.text(S.allComplete), findsOneWidget);
  });

  testWidgets('the shell and today fit a small screen at double text size', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();

    await show(tester, FakeSource(UsageStatus.measured, 14 * 60));
    expect(tester.takeException(), isNull);
    expect(find.text('14 / 20 min'), findsOneWidget);
    expect(find.text(S.tabs[0]).last, findsOneWidget);
    expect(find.text(S.tabs[3]).last, findsOneWidget);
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
  });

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

  testWidgets('shell hands the measured days to the journal', (tester) async {
    await show(tester, FakeSource(UsageStatus.measured, 20 * 60));
    await tester.tap(find.text(S.tabs[1]).last);
    await tester.pumpAndSettle();
    expect(find.byType(JournalScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(JournalScreen),
        matching: find.text(formatDuration(20 * 60)),
      ),
      // The week total and the goal-line label both read 20 min.
      findsNWidgets(2),
    );
    expect(find.textContaining(S.reachedOn(1)), findsOneWidget);
  });

  testWidgets('the shell and journal fit a small screen at double text size', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();

    await show(tester, FakeSource(UsageStatus.measured, 12 * 60));
    await tester.tap(find.text(S.tabs[1]).last);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Week has no day-by-day list any more, only the chart.
    expect(find.text(S.noData), findsNothing);
    final week = find.bySemanticsLabel(S.periods[0]);
    expect(week, findsOneWidget);
    expect(tester.getSize(week).height, greaterThanOrEqualTo(48));

    await tester.tap(find.text(S.periods[1]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(S.periods[2]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
