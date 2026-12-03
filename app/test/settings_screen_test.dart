import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/data/device_apps.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/reminder_channel.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/album.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/milestones.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/screens/start_screen.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes/fake_community.dart';

class FakeSource implements UsageSource {
  FakeSource(this.status, [this.seconds]);

  final UsageStatus status;
  final int? seconds;

  @override
  bool get countsAsMeasurement => status == UsageStatus.measured;

  @override
  Future<UsageDay> readDay(DayWindow day) async => UsageDay(
    localDateKey: day.localDateKey,
    status: status,
    seconds: seconds,
  );
}

class FakeReminder extends ReminderChannel {
  FakeReminder({this.granted = true});

  final bool granted;
  final scheduled =
      <
        ({int minutesOfDay, String? package, int goalMinutes, Duration offset})
      >[];
  int cancels = 0;

  int? get scheduledMinutes =>
      scheduled.isEmpty ? null : scheduled.last.minutesOfDay;

  @override
  Future<void> schedule({
    required int minutesOfDay,
    String? package,
    required int goalMinutes,
    required Duration offset,
    DateTime? readerSince,
  }) async {
    scheduled.add((
      minutesOfDay: minutesOfDay,
      package: package,
      goalMinutes: goalMinutes,
      offset: offset,
    ));
  }

  bool failCancel = false;

  @override
  Future<void> cancel() async {
    if (failCancel) throw StateError('cancel failed');
    cancels++;
  }

  @override
  Future<void> updateToday({required String dateKey, int? seconds}) async {}

  @override
  Future<bool> requestPermission() async => granted;
}

/// A store whose reminder writes can fail, so the screen's error path is
/// reachable without a broken database.
class FailingReminderStore implements LocalStore {
  FailingReminderStore(this._inner);

  final LocalStore _inner;
  bool failReminderWrites = false;

  /// Fails only the next write of this key, so earlier writes have landed.
  String? failOnceKey;

  @override
  Future<void> writeSetting(String key, String? value) async {
    if (key == failOnceKey) {
      failOnceKey = null;
      throw StateError('second reminder write failed');
    }
    if (failReminderWrites &&
        (key == Setting.reminderEnabled || key == Setting.reminderMinutes)) {
      throw StateError('reminder write failed');
    }
    await _inner.writeSetting(key, value);
  }

  @override
  Future<void> close() => _inner.close();
  @override
  Future<Goal?> loadGoal() => _inner.loadGoal();
  @override
  Future<void> saveGoal(Goal goal) => _inner.saveGoal(goal);
  @override
  Future<String?> readSetting(String key) => _inner.readSetting(key);
  @override
  Future<void> saveReader({
    required String package,
    required String label,
    required DateTime since,
  }) => _inner.saveReader(package: package, label: label, since: since);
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

const gateway = ReaderApp(package: 'com.bible.gateway', label: 'Bible Gateway');

/// Serves the app list the reader picker asks the platform for.
void mockInstalledApps(List<ReaderApp> apps) {
  const channel = MethodChannel('vn.biblereminder/usage');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    if (call.method != 'listLaunchableApps') return null;
    return [
      for (final app in apps) {'package': app.package, 'label': app.label},
    ];
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late LocalStore store;
  late AppController controller;
  late FakeCommunityApi api;
  late FakeCommunityAuth auth;

  setUp(() async {
    api = FakeCommunityApi();
    auth = FakeCommunityAuth();
    dir = await Directory.systemTemp.createTemp();
    store = await LocalStore.open(
      // The in-process factory lets a plain pumpAndSettle drive the writes
      // the rows start.
      databaseFactory: databaseFactoryFfiNoIsolate,
      path: '${dir.path}/test.db',
    );
    await store.saveGoal(Goal.parse('20')!);
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  /// Loads an onboarded controller against the real store, pumps the shell and
  /// opens Settings from the Today gear.
  Future<AppController> show(
    WidgetTester tester, {
    UsageStatus status = UsageStatus.measured,
    int? seconds = 20 * 60,
    TargetPlatform platform = TargetPlatform.android,
    bool reminderOn = false,
    ReminderChannel? reminder,
    LocalStore Function(LocalStore inner)? wrapStore,
    CommunityController? community,
  }) async {
    controller = AppController(
      store: wrapStore?.call(store) ?? store,
      sourceFor: (_) => FakeSource(status, seconds),
      clock: () => DateTime(2026, 1, 5),
      deviceOffset: () => Duration.zero,
      platform: platform,
      reminder: reminder,
    );
    await tester.runAsync(() async {
      await store.writeSetting(Setting.readerPackage, 'com.reader');
      await store.writeSetting(Setting.readerLabel, 'YouVersion');
      await store.writeSetting(Setting.installDate, '2020-01-01');
      await store.writeSetting(Setting.onboardingDone, '1');
      if (reminderOn) {
        await store.writeSetting(Setting.reminderEnabled, '1');
        await store.writeSetting(Setting.reminderMinutes, '420');
      }
      await controller.load();
      await tester.pumpWidget(
        MyApp(controller: controller, community: community),
      );
    });
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    return controller;
  }

  bool switchOn(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch)).value;

  /// A controller over the fake server. [userId] is the session the phone
  /// already holds; null models a person who never joined.
  CommunityController community({String? userId}) {
    auth.userId = userId;
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);
    return controller;
  }

  Profile reader({bool isAdmin = false}) => Profile(
    id: 'me',
    name: 'Grace',
    avatar: 2,
    isAdmin: isAdmin,
    nameLocked: false,
    nameChangedAt: null,
  );

  /// Settings now runs past one screen, so a row lower down is scrolled into
  /// view before its tap.
  Future<void> tapRow(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('shows goal, reading app and access state', (tester) async {
    await show(tester);

    expect(find.text(S.settings), findsOneWidget);
    expect(find.text(S.reading), findsOneWidget);
    expect(find.text(S.dailyGoal), findsOneWidget);
    expect(find.text(S.goalMinutes(20)), findsOneWidget);
    expect(find.text(S.readingApp), findsOneWidget);
    expect(find.text('YouVersion'), findsOneWidget);
    expect(find.text(S.usageAccess), findsOneWidget);
    expect(find.text(S.on), findsOneWidget);
  });

  testWidgets('usage access reads S.off while permission is missing', (
    tester,
  ) async {
    await show(tester, status: UsageStatus.permissionMissing, seconds: null);

    expect(find.text(S.usageAccess), findsOneWidget);
    expect(find.text(S.off), findsOneWidget);
    expect(find.text(S.on), findsNothing);
  });

  testWidgets('changing reading app calls setReader and returns', (
    tester,
  ) async {
    mockInstalledApps(const [gateway]);
    final controller = await show(tester);

    await tester.tap(find.text(S.readingApp));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderPicker), findsOneWidget);

    await tester.tap(find.text(gateway.label));
    await tester.pumpAndSettle();

    expect(controller.readerPackage, gateway.package);
    expect(controller.readerLabel, gateway.label);
    expect(find.byType(ReaderPicker), findsNothing);
    expect(find.text(gateway.label), findsOneWidget);
  });

  testWidgets('denied permission leaves reminder off', (tester) async {
    final reminder = FakeReminder(granted: false);
    final controller = await show(tester, reminder: reminder);
    expect(switchOn(tester), isFalse);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(switchOn(tester), isFalse);
    expect(controller.reminderEnabled, isFalse);
    expect(reminder.scheduled, isEmpty);
    expect(find.text(S.notificationsOff), findsOneWidget);
    expect(find.text(S.cantSave), findsNothing);
  });

  testWidgets('enabling schedules with the current reminder settings', (
    tester,
  ) async {
    final reminder = FakeReminder();
    await show(tester, reminder: reminder);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(reminder.scheduled, [
      (
        minutesOfDay: 420,
        package: 'com.reader',
        goalMinutes: 20,
        offset: Duration.zero,
      ),
    ]);
    expect(switchOn(tester), isTrue);
  });

  testWidgets('disabling the reminder cancels it', (tester) async {
    final reminder = FakeReminder();
    final controller = await show(tester, reminderOn: true, reminder: reminder);
    expect(switchOn(tester), isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(reminder.cancels, 1);
    expect(controller.reminderEnabled, isFalse);
    expect(switchOn(tester), isFalse);
  });

  testWidgets('a failed reminder write keeps the previous reminder', (
    tester,
  ) async {
    final reminder = FakeReminder();
    final failing = FailingReminderStore(store);
    final controller = await show(
      tester,
      reminderOn: true,
      reminder: reminder,
      wrapStore: (_) => failing,
    );
    expect(switchOn(tester), isTrue);
    failing.failReminderWrites = true;

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text(S.cantSave), findsOneWidget);
    expect(switchOn(tester), isTrue);
    expect(find.text('7:00 AM'), findsOneWidget);
    expect(controller.reminderEnabled, isTrue);
    expect(controller.reminderMinutes, 420);
    expect(reminder.cancels, 0);
    await tester.runAsync(() async {
      expect(await store.readSetting(Setting.reminderEnabled), '1');
      expect(await store.readSetting(Setting.reminderMinutes), '420');
    });
  });

  for (final failure in ['second write', 'scheduling']) {
    testWidgets('a $failure failure leaves storage on the previous reminder', (
      tester,
    ) async {
      final reminder = FakeReminder();
      final failing = FailingReminderStore(store);
      final controller = await show(
        tester,
        reminderOn: true,
        reminder: reminder,
        wrapStore: (_) => failing,
      );
      if (failure == 'second write') {
        failing.failOnceKey = Setting.reminderMinutes;
      } else {
        reminder.failCancel = true;
      }

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(find.text(S.cantSave), findsOneWidget);
      expect(switchOn(tester), isTrue);
      expect(controller.reminderEnabled, isTrue);
      await tester.runAsync(() async {
        expect(await store.readSetting(Setting.reminderEnabled), '1');
        expect(await store.readSetting(Setting.reminderMinutes), '420');
      });
    });
  }

  testWidgets('back from the goal editor and reader picker saves nothing', (
    tester,
  ) async {
    mockInstalledApps(const [gateway]);
    final controller = await show(tester);

    await tester.tap(find.text(S.dailyGoal));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '40');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(controller.goal?.minutes, 20);
    expect(find.text(S.goalMinutes(20)), findsOneWidget);

    await tester.tap(find.text(S.readingApp));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(controller.readerPackage, 'com.reader');
    expect(controller.readerLabel, 'YouVersion');
    expect(find.text('YouVersion'), findsOneWidget);
  });

  testWidgets('time change reschedules with new minutes', (tester) async {
    final reminder = FakeReminder();
    final controller = await show(tester, reminderOn: true, reminder: reminder);
    expect(switchOn(tester), isTrue);
    expect(find.text('7:00 AM'), findsOneWidget);

    await tester.tap(find.text(S.time));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch to text input mode'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '8');
    await tester.enterText(find.byType(TextField).at(1), '30');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(controller.reminderMinutes, 510);
    expect(reminder.scheduledMinutes, 510);
    expect(find.text('8:30 AM'), findsOneWidget);
  });

  testWidgets('community section appears only for members', (tester) async {
    api.profile = reader();
    await show(tester, community: community(userId: 'me'));

    expect(find.text(S.community), findsOneWidget);
    expect(find.text(S.nameAndPicture), findsOneWidget);
    expect(find.text('Grace'), findsOneWidget);
    expect(find.text(S.hiddenPeople), findsOneWidget);
    expect(find.text(S.signOut), findsOneWidget);
    expect(find.text(S.deleteAccount), findsOneWidget);
    expect(find.text(S.admin), findsNothing);
  });

  testWidgets('settings without a session makes no Community call', (
    tester,
  ) async {
    await show(tester, community: community(userId: null));

    expect(api.calls, isEmpty);
    expect(find.text(S.community), findsNothing);
    expect(find.text(S.signOut), findsNothing);
  });

  testWidgets('delete account asks first and keeps reading data', (
    tester,
  ) async {
    api.profile = reader();
    final communityController = community(userId: 'me');
    final app = await show(tester, community: communityController);
    final goal = app.goal?.minutes;
    final days = [
      for (final day in app.days) '${day.localDateKey}:${day.seconds}',
    ];
    final albumSeconds = app.album?.totalSeconds;
    final unlocked = app.album?.unlockedPieceIds.length;

    await tapRow(tester, S.deleteAccount);

    expect(find.text(S.deleteTitle), findsOneWidget);
    expect(find.text(S.deleteBody), findsOneWidget);
    expect(api.count('deleteAccount'), 0);

    await tester.tap(find.text(S.deleteAccount).last);
    await tester.pumpAndSettle();

    expect(api.count('deleteAccount'), 1);
    expect(communityController.state, CommunityState.signedOut);
    expect(app.goal?.minutes, goal);
    expect(app.days.map((day) => '${day.localDateKey}:${day.seconds}'), days);
    expect(app.album?.totalSeconds, albumSeconds);
    expect(app.album?.unlockedPieceIds.length, unlocked);
    expect(find.text(S.community), findsNothing);
  });

  testWidgets('a confirmation another account outlived deletes nothing', (
    tester,
  ) async {
    api.profile = reader();
    final communityController = community(userId: 'me');
    await show(tester, community: communityController);

    await tapRow(tester, S.deleteAccount);
    expect(find.text(S.deleteTitle), findsOneWidget);
    // Another account signs in while the question is still open.
    auth.signedInAs('b');
    await tester.pump();
    await tester.tap(find.text(S.deleteAccount).last);
    await tester.pumpAndSettle();

    expect(api.count('deleteAccount'), 0);
  });

  testWidgets('cancel keeps the account', (tester) async {
    api.profile = reader();
    final communityController = community(userId: 'me');
    await show(tester, community: communityController);

    await tapRow(tester, S.deleteAccount);
    await tester.tap(find.text(S.cancel));
    await tester.pumpAndSettle();

    expect(api.count('deleteAccount'), 0);
    expect(communityController.state, CommunityState.member);
    expect(find.text(S.community), findsOneWidget);
  });

  testWidgets('a failed delete keeps the account and says Cant reach', (
    tester,
  ) async {
    api.profile = reader();
    api.failures['deleteAccount'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    final communityController = community(userId: 'me');
    await show(tester, community: communityController);

    await tapRow(tester, S.deleteAccount);
    await tester.tap(find.text(S.deleteAccount).last);
    await tester.pumpAndSettle();

    expect(find.text(S.cantReach), findsOneWidget);
    expect(communityController.state, CommunityState.member);
    expect(find.text(S.community), findsOneWidget);
  });

  testWidgets('sign out drops the session even when the call fails', (
    tester,
  ) async {
    api.profile = reader();
    auth.signOutFailure = const CommunityException(
      CommunityFailure.unavailable,
    );
    final communityController = community(userId: 'me');
    await show(tester, community: communityController);

    await tapRow(tester, S.signOut);

    expect(tester.takeException(), isNull);
    expect(communityController.state, CommunityState.signedOut);
    expect(find.text(S.community), findsNothing);
  });

  testWidgets('admin row only for admins', (tester) async {
    api.profile = reader(isAdmin: true);
    await show(tester, community: community(userId: 'me'));

    expect(find.text(S.admin), findsOneWidget);
    expect(find.text(S.allPosts), findsOneWidget);

    await tapRow(tester, S.allPosts);

    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('iOS hides reading rows', (tester) async {
    await show(tester, platform: TargetPlatform.iOS);

    expect(find.text(S.settings), findsOneWidget);
    expect(find.text(S.dailyGoal), findsOneWidget);
    expect(find.text(S.version), findsOneWidget);
    expect(find.text(S.readingApp), findsNothing);
    expect(find.text(S.usageAccess), findsNothing);
    expect(find.text(S.dailyReminder), findsNothing);
    expect(find.text(S.time), findsNothing);
  });

  testWidgets('settings fit a small screen at double text size', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();

    await show(tester);

    expect(tester.takeException(), isNull);
    expect(find.text(S.settings), findsOneWidget);
    final switchRow = find.bySemanticsLabel(S.dailyReminder);
    expect(switchRow, findsOneWidget);
    expect(tester.getSize(switchRow).height, greaterThanOrEqualTo(48));
    for (final label in [S.dailyGoal, S.readingApp, S.usageAccess, S.time]) {
      final row = find
          .ancestor(of: find.text(label), matching: find.byType(InkWell))
          .first;
      expect(
        tester.getSize(row).height,
        greaterThanOrEqualTo(48),
        reason: label,
      );
    }
    semantics.dispose();
  });
}
