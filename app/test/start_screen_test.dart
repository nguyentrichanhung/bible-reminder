import 'dart:async';
import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/device_apps.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/reminder_channel.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/album.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/milestones.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/screens/journal_screen.dart';
import 'package:bible_reminder/screens/start_screen.dart';
import 'package:bible_reminder/screens/today_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeSource implements UsageSource {
  FakeSource(this.status);

  UsageStatus status;

  @override
  bool get countsAsMeasurement => status == UsageStatus.measured;

  @override
  Future<UsageDay> readDay(DayWindow day) async =>
      UsageDay(localDateKey: day.localDateKey, status: status);
}

class FakeReminder extends ReminderChannel {
  int? scheduledMinutes;
  bool granted = true;

  @override
  Future<void> schedule({
    required int minutesOfDay,
    String? package,
    required int goalMinutes,
    required Duration offset,
    DateTime? readerSince,
  }) async => scheduledMinutes = minutesOfDay;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> updateToday({required String dateKey, int? seconds}) async {}

  @override
  Future<bool> requestPermission() async => granted;
}

const youVersion = ReaderApp(
  package: youVersionPackage,
  label: 'YouVersion Bible',
);
const gateway = ReaderApp(package: 'com.bible.gateway', label: 'Bible Gateway');
const chrome = ReaderApp(package: 'com.android.chrome', label: 'Chrome');
const notes = ReaderApp(package: 'com.example.notes', label: 'Notes');

Future<LocalStore> openStore() async {
  sqfliteFfiInit();
  final dir = await Directory.systemTemp.createTemp();
  final store = await LocalStore.open(
    // The isolate-backed factory needs the real event loop; the in-process one
    // lets a plain pumpAndSettle drive the onboarding writes.
    databaseFactory: databaseFactoryFfiNoIsolate,
    path: '${dir.path}/test.db',
  );
  addTearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });
  return store;
}


/// A store whose writes can be made to fail, so the screen's error path is
/// reachable without a broken database.
class FailingStore implements LocalStore {
  FailingStore(this._inner);

  final LocalStore _inner;
  bool failGoalSave = false;
  bool failSettingWrite = false;

  /// Fails only the writes of this key, so earlier writes have landed.
  String? failKey;

  /// Records every setting write, so a repeated tap is visible.
  final settingWrites = <String>[];
  int goalSaves = 0;

  /// Holds the goal write open so a test can tap twice mid-save.
  Completer<void>? goalGate;

  /// Holds the completion write open so a test can tap twice mid-save.
  Completer<void>? settingGate;

  @override
  Future<void> saveGoal(Goal goal) async {
    goalSaves++;
    if (failGoalSave) throw StateError('goal write failed');
    final gate = goalGate;
    if (gate != null) await gate.future;
    await _inner.saveGoal(goal);
  }

  @override
  Future<void> writeSetting(String key, String? value) async {
    settingWrites.add(key);
    if (failSettingWrite || key == failKey) {
      throw StateError('setting write failed');
    }
    final gate = settingGate;
    if (gate != null && key == Setting.onboardingDone) await gate.future;
    await _inner.writeSetting(key, value);
  }

  @override
  Future<void> close() => _inner.close();
  @override
  Future<Goal?> loadGoal() => _inner.loadGoal();
  @override
  Future<String?> readSetting(String key) => _inner.readSetting(key);
  @override
  Future<void> saveReader({
    required String package,
    required String label,
    required DateTime since,
  }) async {
    if (failSettingWrite) throw StateError('reader save failed');
    await _inner.saveReader(package: package, label: label, since: since);
  }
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
  Future<void> markMilestonesSeen(Set<String> codes) =>
      _inner.markMilestonesSeen(codes);
  @override
  Future<List<UsageDay>> readDays(String fromDateKey, String untilDateKey) =>
      _inner.readDays(fromDateKey, untilDateKey);
}


/// A small screen scrolls, so a tap target may start below the fold.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String field(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

/// [existingGoal] stores a goal with onboarding unfinished, so Start opens at
/// the Reader step.
Future<AppController> pumpOnboarding(
  WidgetTester tester, {
  bool existingGoal = false,
  List<ReaderApp> apps = const [youVersion, gateway, chrome, notes],
  UsageStatus status = UsageStatus.permissionMissing,
  UsageSource? source,
  ReaderApp? preselected,
  ReminderChannel? reminder,
  TargetPlatform platform = TargetPlatform.android,
  LocalStore Function(LocalStore inner)? wrapStore,
  Size? size,
  double textScale = 1,
  double keyboard = 0,
}) async {
  if (size != null || textScale != 1 || keyboard != 0) {
    tester.view.devicePixelRatio = 1;
    if (size != null) tester.view.physicalSize = size;
    if (keyboard != 0) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    }
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  late AppController controller;
  await tester.runAsync(() async {
    final opened = await openStore();
    final store = wrapStore?.call(opened) ?? opened;
    if (existingGoal) {
      await store.saveGoal(Goal.parse('20')!);
      await store.writeSetting(Setting.onboardingDone, '0');
    }
    if (preselected != null) {
      await store.writeSetting(Setting.readerPackage, preselected.package);
      await store.writeSetting(Setting.readerLabel, preselected.label);
    }
    controller = AppController(
      store: store,
      sourceFor: (_) => source ?? FakeSource(status),
      platform: platform,
      reminder: reminder,
    );
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: editorialTheme,
        home: StartScreen(controller: controller, loadApps: () async => apps),
      ),
    );
  });
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  test('Goal.parse accepts only integers from 1 to 180', () {
    expect(Goal.parse('1')?.minutes, 1);
    expect(Goal.parse('180')?.minutes, 180);
    for (final value in ['', '0', '181', '1.5', '-1', 'abc']) {
      expect(Goal.parse(value), isNull, reason: value);
    }
  });

  testWidgets('goal step defaults to 20 and chips select', (tester) async {
    await pumpOnboarding(tester);

    expect(find.text(S.goalTitle), findsOneWidget);
    expect(field(tester), '20');

    await tester.tap(find.text('30'));
    await tester.pumpAndSettle();
    expect(field(tester), '30');

    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();
    expect(find.text(S.readerTitle), findsOneWidget);
  });

  testWidgets('typing 0 shows S.goalError and does not continue', (
    tester,
  ) async {
    await pumpOnboarding(tester);

    await tester.enterText(find.byType(TextField), '0');
    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();

    expect(find.text(S.goalError), findsOneWidget);
    expect(find.text(S.goalTitle), findsOneWidget);
  });

  testWidgets('stepper announces the action and stops at boundaries', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpOnboarding(tester);

    expect(find.bySemanticsLabel(S.decrease), findsOneWidget);
    expect(find.bySemanticsLabel(S.increase), findsOneWidget);

    await tester.enterText(find.byType(TextField), '1');
    await tester.tap(find.bySemanticsLabel(S.decrease));
    await tester.pump();
    expect(field(tester), '1');

    await tester.tap(find.bySemanticsLabel(S.increase));
    await tester.pump();
    expect(field(tester), '2');

    await tester.enterText(find.byType(TextField), '180');
    await tester.tap(find.bySemanticsLabel(S.increase));
    await tester.pump();
    expect(field(tester), '180');

    await tester.tap(find.bySemanticsLabel(S.decrease));
    await tester.pump();
    expect(field(tester), '179');
    semantics.dispose();
  });

  testWidgets(
    'reader step shows bible apps first and Show all apps reveals the rest',
    (tester) async {
      await pumpOnboarding(tester, existingGoal: true);

      expect(find.text(youVersion.label), findsOneWidget);
      expect(find.text(gateway.label), findsOneWidget);
      expect(find.text(chrome.label), findsNothing);
      expect(find.text(notes.label), findsNothing);
      expect(find.text(S.showAllApps), findsOneWidget);

      await tester.tap(find.text(S.showAllApps));
      await tester.pumpAndSettle();

      expect(find.text(chrome.label), findsOneWidget);
      expect(find.text(notes.label), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(gateway.label)).dy,
        lessThan(tester.getTopLeft(find.text(chrome.label)).dy),
      );
      expect(
        tester.getTopLeft(find.text(youVersion.label)).dy,
        lessThan(tester.getTopLeft(find.text(gateway.label)).dy),
      );
    },
  );

  testWidgets('reader step with no apps shows S.noApps', (tester) async {
    await pumpOnboarding(tester, existingGoal: true, apps: const []);

    expect(find.text(S.noApps), findsOneWidget);
  });

  testWidgets('Continue stays disabled until an app is selected', (
    tester,
  ) async {
    await pumpOnboarding(tester, existingGoal: true);

    FilledButton cont() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, S.cont));
    expect(cont().onPressed, isNull);

    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();
    expect(cont().onPressed, isNotNull);
  });

  testWidgets('the picked reader is marked in black', (tester) async {
    await pumpOnboarding(tester, existingGoal: true);
    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();

    final tile = tester.widget<Container>(
      find
          .ancestor(of: find.text(gateway.label), matching: find.byType(Container))
          .first,
    );
    final border = (tile.decoration! as BoxDecoration).border! as Border;
    expect(border.top.color, Palette.ink);
  });

  testWidgets('Not now still reaches the reminder step', (tester) async {
    await pumpOnboarding(tester, existingGoal: true);
    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();

    expect(find.text(S.accessTitle(gateway.label)), findsOneWidget);
    expect(find.text(S.accessBody), findsOneWidget);
    expect(find.text(S.inSettings), findsOneWidget);
    expect(find.text(S.accessPath), findsOneWidget);

    await tester.tap(find.text(S.notNow));
    await tester.pumpAndSettle();

    expect(find.text(S.reminderTitle), findsOneWidget);
    expect(find.text(S.turnOnReminder), findsOneWidget);
    expect(find.text(S.skip), findsOneWidget);
  });

  testWidgets('Skip completes onboarding with reminder off', (tester) async {
    final reminder = FakeReminder();
    final controller = await pumpOnboarding(
      tester,
      existingGoal: true,
      reminder: reminder,
    );
    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.notNow));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.skip));
    await tester.pumpAndSettle();

    expect(
      await tester.runAsync(
        () => controller.store.readSetting(Setting.onboardingDone),
      ),
      '1',
    );
    expect(controller.reminderEnabled, isFalse);
    expect(
      await tester.runAsync(
        () => controller.store.readSetting(Setting.reminderEnabled),
      ),
      '0',
    );
    expect(reminder.scheduledMinutes, isNull);
  });

  testWidgets('Turn on reminder stores the time and finishes', (tester) async {
    final reminder = FakeReminder();
    final controller = await pumpOnboarding(
      tester,
      existingGoal: true,
      reminder: reminder,
    );
    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.notNow));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.turnOnReminder));
    await tester.pumpAndSettle();

    expect(reminder.scheduledMinutes, 420);
    expect(
      await tester.runAsync(
        () => controller.store.readSetting(Setting.reminderMinutes),
      ),
      '420',
    );
    expect(
      await tester.runAsync(
        () => controller.store.readSetting(Setting.onboardingDone),
      ),
      '1',
    );
  });

  testWidgets('a pending reminder save ignores a second tap', (tester) async {
    final controller = await pumpOnboarding(
      tester,
      existingGoal: true,
      reminder: FakeReminder(),
      wrapStore: FailingStore.new,
    );
    final store = controller.store as FailingStore;
    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.notNow));
    await tester.pumpAndSettle();
    expect(find.text(S.turnOnReminder), findsOneWidget);
    store.settingWrites.clear();
    store.settingGate = Completer<void>();

    final turnOn = find.text(S.turnOnReminder);
    await tester.tap(turnOn);
    await tester.pump();
    await tester.tap(turnOn);
    await tester.pump();
    expect(
      store.settingWrites.where((key) => key == Setting.onboardingDone),
      hasLength(1),
    );

    await tester.runAsync(() async {
      store.settingGate!.complete();
      for (
        var waits = 0;
        waits < 100 && !controller.onboardingDone;
        waits++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(
      store.settingWrites.where((key) => key == Setting.onboardingDone),
      hasLength(1),
    );
    expect(controller.onboardingDone, isTrue);
  });

  testWidgets('a failed completion write stays on the reminder step', (
    tester,
  ) async {
    final controller = await pumpOnboarding(
      tester,
      existingGoal: true,
      reminder: FakeReminder(),
      wrapStore: FailingStore.new,
    );
    final store = controller.store as FailingStore;
    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.notNow));
    await tester.pumpAndSettle();

    store.failKey = Setting.onboardingDone;
    await tester.tap(find.text(S.skip));
    await tester.pumpAndSettle();

    expect(find.text(S.cantSave), findsOneWidget);
    expect(find.text(S.reminderTitle), findsOneWidget);
    expect(controller.onboardingDone, isFalse);
    expect(
      await tester.runAsync(
        () => controller.store.readSetting(Setting.onboardingDone),
      ),
      '0',
    );
  });

  testWidgets('a denied permission finishes with the reminder off', (
    tester,
  ) async {
    final controller = await pumpOnboarding(
      tester,
      existingGoal: true,
      reminder: FakeReminder()..granted = false,
    );
    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.notNow));
    await tester.pumpAndSettle();

    await tester.tap(find.text(S.turnOnReminder));
    await tester.pumpAndSettle();

    expect(find.text(S.notificationsOff), findsOneWidget);
    expect(controller.onboardingDone, isTrue);
    expect(controller.reminderEnabled, isFalse);
  });

  testWidgets('permission granted while away advances to the reminder step', (
    tester,
  ) async {
    final source = FakeSource(UsageStatus.permissionMissing);
    await pumpOnboarding(
      tester,
      existingGoal: true,
      source: source,
      preselected: gateway,
    );
    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();
    expect(find.text(S.accessTitle(gateway.label)), findsOneWidget);

    source.status = UsageStatus.measured;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text(S.reminderTitle), findsOneWidget);
  });

  testWidgets('existing user starts at reader step', (tester) async {
    late AppController controller;
    await tester.runAsync(() async {
      final store = await openStore();
      await store.saveGoal(Goal.parse('25')!);
      await store.writeSetting(Setting.onboardingDone, '0');
      controller = AppController(
        store: store,
        sourceFor: (_) => FakeSource(UsageStatus.permissionMissing),
        platform: TargetPlatform.android,
      );
      await tester.pumpWidget(MyApp(controller: controller));
      await controller.load();
    });
    await tester.pumpAndSettle();

    expect(find.text(S.readerTitle), findsOneWidget);
    expect(find.text(S.goalTitle), findsNothing);
  });

  testWidgets('iOS shows only goal step', (tester) async {
    final controller = await pumpOnboarding(
      tester,
      platform: TargetPlatform.iOS,
    );

    expect(find.text(S.goalTitle), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();

    expect(find.text(S.readerTitle), findsNothing);
    expect(find.text(S.reminderTitle), findsNothing);
    expect(controller.goal?.minutes, 20);
    expect(
      await tester.runAsync(
        () => controller.store.readSetting(Setting.onboardingDone),
      ),
      '1',
    );
  });

  // Shell behaviour, not onboarding copy.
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
      sourceFor: (_) => FakeSource(UsageStatus.unavailable),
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

  testWidgets('a failed goal save shows S.cantSave and stays on the goal step', (
    tester,
  ) async {
    final controller = await pumpOnboarding(tester, wrapStore: FailingStore.new);
    (controller.store as FailingStore).failGoalSave = true;

    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();

    expect(find.text(S.cantSave), findsOneWidget);
    expect(find.text(S.goalTitle), findsOneWidget);
    expect(find.text(S.readerTitle), findsNothing);
    expect(controller.goal, isNull);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, S.cont))
          .onPressed,
      isNotNull,
    );
  });


  testWidgets('a pending goal save ignores a second tap and advances once', (
    tester,
  ) async {
    final controller = await pumpOnboarding(tester, wrapStore: FailingStore.new);
    final store = controller.store as FailingStore;
    store.goalGate = Completer<void>();

    final cont = find.widgetWithText(FilledButton, S.cont);
    await tester.tap(cont);
    await tester.pump();
    await tester.tap(cont);
    await tester.pump();
    expect(store.goalSaves, 1);

    await tester.runAsync(() async {
      store.goalGate!.complete();
      // The write and the step change both need the real event loop.
      for (
        var waits = 0;
        waits < 100 && find.text(S.readerTitle).evaluate().isEmpty;
        waits++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(store.goalSaves, 1);
    expect(find.text(S.readerTitle), findsOneWidget);
    expect(find.text(S.goalTitle), findsNothing);
    expect(find.text(S.accessBody), findsNothing);
  });
  testWidgets('a failed reader save shows S.cantSave and stays on the reader step', (
    tester,
  ) async {
    final controller = await pumpOnboarding(
      tester,
      existingGoal: true,
      wrapStore: FailingStore.new,
    );
    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();
    (controller.store as FailingStore).failSettingWrite = true;

    await tester.tap(find.widgetWithText(FilledButton, S.cont));
    await tester.pumpAndSettle();

    expect(find.text(S.cantSave), findsOneWidget);
    expect(find.text(S.readerTitle), findsOneWidget);
    expect(find.text(S.accessBody), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, S.cont))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('a failed goal edit shows S.cantSave and keeps the editor open', (
    tester,
  ) async {
    late FailingStore store;
    await tester.runAsync(() async {
      final opened = await openStore();
      await opened.saveGoal(Goal.parse('20')!);
      await opened.writeSetting(Setting.onboardingDone, '1');
      store = FailingStore(opened);
      final controller = AppController(
        store: store,
        sourceFor: (_) => FakeSource(UsageStatus.unavailable),
        platform: TargetPlatform.android,
      );
      await tester.pumpWidget(MyApp(controller: controller));
      await controller.load();
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.goalPill(20)));
    await tester.pumpAndSettle();
    expect(find.text(S.dailyGoal), findsOneWidget);

    store.failGoalSave = true;
    await tester.enterText(find.byType(TextField), '40');
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();

    expect(find.text(S.cantSave), findsOneWidget);
    expect(find.text(S.dailyGoal), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, S.save))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('every step fits 320x568 at text scale 2', (tester) async {
    await pumpOnboarding(
      tester,
      existingGoal: true,
      size: const Size(320, 568),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(find.text(S.readerTitle), findsOneWidget);

    await tapVisible(tester, find.text(gateway.label));
    expect(tester.takeException(), isNull);

    await tapVisible(tester, find.widgetWithText(FilledButton, S.cont));
    expect(tester.takeException(), isNull);
    expect(find.text(S.accessBody), findsOneWidget);

    await tapVisible(tester, find.text(S.notNow));
    expect(tester.takeException(), isNull);
    expect(find.text(S.reminderTitle), findsOneWidget);

    await tapVisible(tester, find.text(S.skip));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the goal step fits 320x568 with the keyboard up', (tester) async {
    await pumpOnboarding(
      tester,
      size: const Size(320, 568),
      textScale: 2,
      keyboard: 300,
    );
    expect(tester.takeException(), isNull);
    expect(find.text(S.goalTitle), findsOneWidget);
    expect(find.widgetWithText(FilledButton, S.cont), findsOneWidget);
  });

  testWidgets('the remaining steps fit 320x568 with the keyboard up', (
    tester,
  ) async {
    await pumpOnboarding(
      tester,
      existingGoal: true,
      size: const Size(320, 568),
      textScale: 2,
      keyboard: 300,
    );
    expect(tester.takeException(), isNull);

    await tapVisible(tester, find.text(gateway.label));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.cont));
    expect(tester.takeException(), isNull);
    expect(find.text(S.accessBody), findsOneWidget);

    await tapVisible(tester, find.text(S.notNow));
    expect(tester.takeException(), isNull);
    expect(find.text(S.reminderTitle), findsOneWidget);
  });

  testWidgets('a preselected app that is not a Bible app stays listed', (
    tester,
  ) async {
    await pumpOnboarding(tester, existingGoal: true, preselected: chrome);

    expect(find.text(chrome.label), findsOneWidget);
    expect(find.text(notes.label), findsNothing);
    expect(find.text(S.showAllApps), findsOneWidget);
  });

  testWidgets('a long app list scrolls without overflowing', (tester) async {
    final many = [
      youVersion,
      gateway,
      for (var index = 1; index <= 30; index++)
        ReaderApp(package: 'com.example.app$index', label: 'App $index'),
    ];
    await pumpOnboarding(tester, existingGoal: true, apps: many);

    await tester.tap(find.text(S.showAllApps));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(find.text('App 30'), 200);
    expect(find.text('App 30'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
