import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/milestones.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/screens/album_screen.dart';
import 'package:bible_reminder/screens/painting_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:bible_reminder/ui/widgets/milestone_card.dart';
import 'package:bible_reminder/ui/widgets/painting_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes/fake_community.dart';

class NoReading implements UsageSource {
  @override
  bool get countsAsMeasurement => true;

  @override
  Future<UsageDay> readDay(DayWindow day) async =>
      UsageDay(localDateKey: day.localDateKey, status: UsageStatus.unavailable);
}

Widget page(Widget child) => MaterialApp(theme: editorialTheme, home: child);

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late LocalStore store;
  late AppController controller;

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

  Future<void> add(String date, int seconds, DateTime now) =>
      store.upsertMeasuredDay(
        UsageDay(
          localDateKey: date,
          status: UsageStatus.measured,
          seconds: seconds,
        ),
        goalMinutes: 20,
        isToday: false,
        now: now,
      );

  /// Pieces unlocked before the album stored dates, the way the v1–v3 databases
  /// left them: raw SQL, because production no longer writes undated unlocks.
  Future<void> seedUndatedUnlocks(Set<String> pieceIds) async {
    final path = '${dir.path}/test.db';
    await store.close();
    final db = await databaseFactoryFfi.openDatabase(path);
    for (final id in pieceIds) {
      await db.insert('unlocked_pieces', {
        'piece_id': id,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await db.close();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: path,
    );
  }

  /// Loads the controller against the real store, then pumps the whole shell;
  /// `album` taps the Album tab.
  Future<void> show(
    WidgetTester tester, {
    TargetPlatform platform = TargetPlatform.android,
    bool album = true,
    CommunityController? community,
  }) async {
    controller = AppController(
      store: store,
      sourceFor: (_) => NoReading(),
      clock: () => DateTime(2026, 1, 5),
      platform: platform,
    );
    await tester.runAsync(() async {
      await store.writeSetting(Setting.readerPackage, 'reader');
      await store.writeSetting(Setting.installDate, '2020-01-01');
      await store.writeSetting(Setting.onboardingDone, '1');
      await controller.load();
      await tester.pumpWidget(
        MyApp(controller: controller, community: community),
      );
    });
    await tester.pump();
    if (album) {
      await tester.tap(find.text(S.tabs[2]).last);
      await tester.pumpAndSettle();
    }
  }

  Future<void> openDetail(WidgetTester tester, int index) async {
    final album = controller.album!;
    await tester.pumpWidget(
      page(PaintingScreen(state: album.pictures[index], album: album)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('summary counts completed paintings and total time', (
    tester,
  ) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    await show(tester);
    expect(find.text('1 of 12 paintings · 1 h 6 min read'), findsOneWidget);
    expect(find.text(S.allComplete), findsNothing);
  });

  testWidgets('a complete album says so under the summary', (tester) async {
    await tester.runAsync(
      () => add('2026-01-04', 45 * 3600, DateTime.utc(2026, 1, 5)),
    );
    await show(tester);
    expect(find.text('12 of 12 paintings · 45 h read'), findsOneWidget);
    expect(find.text(S.allComplete), findsOneWidget);
  });

  testWidgets('current painting shows minutes to go, later ones Locked', (
    tester,
  ) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    await show(tester);
    expect(find.text('24 min to go'), findsOneWidget);
    expect(find.text(S.locked), findsNWidgets(10));
  });

  testWidgets('a complete painting shows its reference', (tester) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    await show(tester);
    expect(find.text('Mark 4:28'), findsOneWidget);
    expect(find.text('Mark 4:39'), findsNothing);
  });

  testWidgets('each painting tile names its opened pieces', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    await show(tester);
    Finder row(String title, int pieces) => find.bySemanticsLabel(
      RegExp('^${RegExp.escape(S.paintingProgress(title, pieces))}, .+'),
    );
    final seed = row('The Seed', 3);
    expect(seed, findsOneWidget);
    expect(row('Through the Storm', 0), findsOneWidget);
    final hills = row('The Hills', 0);
    expect(hills, findsOneWidget);
    // The row's fact (reference, time to go, or Locked) is part of the label.
    expect(
      tester.getSemantics(hills),
      isSemantics(
        isButton: true,
        label: '${S.paintingProgress('The Hills', 0)}, ${S.locked}',
      ),
    );
    expect(tester.getSize(hills).height, greaterThanOrEqualTo(48));
    semantics.dispose();
  });

  testWidgets('tapping a complete painting opens it and back returns', (
    tester,
  ) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    await show(tester);
    await tester.tap(find.text('The Seed'));
    await tester.pumpAndSettle();
    expect(find.byType(PaintingScreen), findsOneWidget);
    expect(find.text('Completed Jan 5'), findsOneWidget);
    expect(find.textContaining('full grain in the ear'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(AlbumScreen), findsOneWidget);
    expect(find.text('1 of 12 paintings · 1 h 6 min read'), findsOneWidget);
  });

  testWidgets('tapping a locked painting opens only its opened pieces', (
    tester,
  ) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    await show(tester);
    final hills = find.text('The Hills');
    await tester.ensureVisible(hills);
    await tester.pumpAndSettle();
    await tester.tap(hills);
    await tester.pumpAndSettle();
    expect(find.byType(PaintingScreen), findsOneWidget);
    expect(find.text('Wings and Mountains · 3 of 3'), findsOneWidget);
    expect(find.text(S.locked), findsOneWidget);
    expect(find.textContaining('lift up my eyes'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(AlbumScreen), findsOneWidget);
  });

  testWidgets('detail of a complete painting shows verse and date', (
    tester,
  ) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    await show(tester, album: false);
    await openDetail(tester, 0);
    expect(find.text('From Seed to Peace · 1 of 3'), findsOneWidget);
    expect(find.text('The Seed'), findsOneWidget);
    expect(
      find.text(
        'For the earth bears fruit: first the blade, then the ear, then the '
        'full grain in the ear.',
      ),
      findsOneWidget,
    );
    expect(find.text('Mark 4:28'), findsOneWidget);
    expect(find.text('Completed Jan 5'), findsOneWidget);
    expect(find.text(S.locked), findsNothing);
  });

  testWidgets('detail of an incomplete painting hides the verse', (
    tester,
  ) async {
    // 91 minutes: the storm's first piece is open, the second is not.
    await tester.runAsync(
      () => add('2026-01-04', 5500, DateTime.utc(2026, 1, 5)),
    );
    await show(tester, album: false);
    await openDetail(tester, 1);
    expect(find.text('Through the Storm'), findsOneWidget);
    expect(find.textContaining('great calm'), findsNothing);
    expect(find.text('Mark 4:39'), findsNothing);
    expect(find.text('29 min to the next piece'), findsOneWidget);
    expect(find.text('Completed Jan 5'), findsNothing);
  });

  testWidgets('detail of a locked painting shows only Locked', (tester) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    await show(tester, album: false);
    await openDetail(tester, 2);
    expect(find.text('Green Pastures'), findsOneWidget);
    expect(find.textContaining('green pastures'), findsNothing);
    expect(find.text(S.locked), findsOneWidget);
  });

  testWidgets('a painting completed before dates were stored shows none', (
    tester,
  ) async {
    await tester.runAsync(
      () => seedUndatedUnlocks({'seed-1', 'seed-2', 'seed-3'}),
    );
    await show(tester, album: false);
    expect(controller.album!.pictures.first.complete, isTrue);
    expect(controller.album!.pictures.first.completedAt, isNull);
    await openDetail(tester, 0);
    expect(find.text('Mark 4:28'), findsOneWidget);
    expect(find.textContaining('Completed'), findsNothing);
    expect(find.textContaining('null'), findsNothing);
  });

  testWidgets('milestones list newest first and open their card', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await add('2026-01-04', 2400, DateTime.utc(2026, 1, 4));
      await add('2026-01-05', 1200, DateTime.utc(2026, 1, 5));
    });
    await show(tester);
    expect(find.text(S.milestones), findsOneWidget);
    final seeded = find.text(milestoneLabel('painting:seed'));
    expect(seeded, findsOneWidget);
    expect(find.text('Jan 5'), findsOneWidget);
    expect(find.text(S.days(1)), findsOneWidget);
    expect(find.text('Jan 4'), findsOneWidget);
    // Community is unconfigured in this app, so no milestone can be shared.
    expect(find.text(S.share), findsNothing);
    expect(
      tester.getTopLeft(seeded).dy,
      lessThan(tester.getTopLeft(find.text(S.days(1))).dy),
    );

    await tester.ensureVisible(seeded);
    await tester.pumpAndSettle();
    await tester.tap(seeded);
    await tester.pumpAndSettle();
    expect(find.byType(MilestoneCard), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.widgetWithText(AppBar, S.milestones), findsNothing);
  });

  testWidgets('album rows show Share only for unposted milestones', (
    tester,
  ) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    final api = FakeCommunityApi()
      ..postCodes = {'painting:seed'}
      ..profile = const Profile(
        id: 'me',
        name: 'Grace',
        avatar: 2,
        isAdmin: false,
        nameLocked: false,
        nameChangedAt: null,
      );
    final auth = FakeCommunityAuth()..userId = 'me';
    final community = CommunityController(api: api, auth: auth);
    addTearDown(community.dispose);
    await community.start();
    await show(tester, community: community);

    // painting:seed is posted; goal-days:1 is not.
    expect(find.text(S.shared), findsOneWidget);
    final semantics = tester.ensureSemantics();
    final share = find.bySemanticsLabel(S.share);
    expect(share, findsOneWidget);
    expect(tester.getSize(share).height, greaterThanOrEqualTo(48));
    semantics.dispose();

    await tester.ensureVisible(find.text(S.share));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.share));
    await tester.pumpAndSettle();

    // Shared in place: the album stays, and both rows now read Shared.
    expect(api.callsOf('createPost').single.args['code'], 'goal-days:1');
    expect(find.byType(AlbumScreen), findsOneWidget);
    expect(find.text(S.share), findsNothing);
    expect(find.text(S.shared), findsNWidgets(2));
  });

  testWidgets('opening the album makes no call before a tap', (tester) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    final api = FakeCommunityApi();
    final community = CommunityController(api: api, auth: FakeCommunityAuth());
    addTearDown(community.dispose);
    await show(tester, community: community);

    expect(api.calls, isEmpty);
    expect(community.state, CommunityState.loading);
    expect(find.text(S.share), findsNWidgets(2));

    final seeded = find.text(milestoneLabel('painting:seed'));
    await tester.ensureVisible(seeded);
    await tester.pumpAndSettle();
    await tester.tap(seeded);
    await tester.pumpAndSettle();

    expect(find.byType(MilestoneCard), findsOneWidget);
    expect(find.text(S.share), findsOneWidget);
    expect(api.calls, isEmpty);
  });

  testWidgets('iPhone shows the Screen Time line instead of the summary', (
    tester,
  ) async {
    await tester.runAsync(
      () => add('2026-01-04', 4000, DateTime.utc(2026, 1, 5)),
    );
    await show(tester, platform: TargetPlatform.iOS);
    expect(find.text(S.reportOnly), findsOneWidget);
    expect(find.textContaining('paintings ·'), findsNothing);
  });

  testWidgets('album and painting fit a small screen at double text size', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.runAsync(
      () => add('2026-01-04', 5500, DateTime.utc(2026, 1, 5)),
    );
    await show(tester);
    expect(tester.takeException(), isNull);

    // The painting page opens from Today's tile.
    await tester.tap(find.text(S.tabs[0]).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(PaintingView));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PaintingView));
    await tester.pumpAndSettle();
    expect(find.byType(PaintingScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
