import 'dart:async';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_auth.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/screens/community_screen.dart';
import 'package:bible_reminder/screens/today_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/format.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:bible_reminder/ui/widgets/avatar.dart';
import 'package:bible_reminder/ui/widgets/milestone_card.dart';
import 'package:bible_reminder/ui/widgets/painting_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes/fake_community.dart';

class _UnavailableSource implements UsageSource {
  @override
  bool get countsAsMeasurement => false;

  @override
  Future<UsageDay> readDay(DayWindow day) async =>
      UsageDay(localDateKey: day.localDateKey, status: UsageStatus.unavailable);
}

FeedPost post(
  String id, {
  String author = 'other',
  String name = 'Other Reader',
  int avatar = 1,
  String code = 'painting:seed',
  DateTime? created,
  Reaction? mine,
  int amen = 0,
}) => FeedPost(
  id: id,
  authorId: author,
  authorName: name,
  authorAvatar: avatar,
  code: code,
  createdAt: created ?? DateTime.now().subtract(const Duration(minutes: 5)),
  counts: {Reaction.amen: amen, Reaction.wellDone: 0, Reaction.keepGoing: 0},
  mine: mine,
  isMine: author == 'me',
);

Profile profile({String name = 'Grace'}) => Profile(
  id: 'me',
  name: name,
  avatar: 3,
  isAdmin: false,
  nameLocked: false,
  nameChangedAt: null,
);

void main() {
  sqfliteFfiInit();
  late FakeCommunityApi api;
  late FakeCommunityAuth auth;
  late CommunityController controller;

  setUp(() {
    api = FakeCommunityApi();
    auth = FakeCommunityAuth();
    controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);
  });

  Future<void> show(WidgetTester tester) async {
    // Tall enough that a post's header and reaction pills are on screen.
    tester.view.physicalSize = const Size(480, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: editorialTheme,
        home: Scaffold(body: CommunityScreen(controller: controller)),
      ),
    );
    await tester.pump();
  }

  /// The app over a real store, with the Community controller from [setUp].
  /// Drags the feed down far enough to start a refresh.
  Future<void> pull(WidgetTester tester) async {
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<AppController> loadedApp(WidgetTester tester) async {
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
    final app = AppController(
      store: store,
      sourceFor: (_) => _UnavailableSource(),
      platform: TargetPlatform.android,
    );
    await tester.runAsync(app.load);
    return app;
  }

  testWidgets('signed out shows the join tile and the feed', (tester) async {
    api.feedPosts = [post('p1')];

    await controller.start();
    await show(tester);

    expect(controller.state, CommunityState.signedOut);
    expect(find.text(S.joinTitle), findsOneWidget);
    expect(find.text(S.joinBody), findsOneWidget);
    expect(find.text(S.continueGoogle), findsOneWidget);
    expect(find.text('Other Reader'), findsOneWidget);
  });

  testWidgets(
    'the feed shows nothing below the title while the first page loads',
    (tester) async {
      api.feedPosts = [post('p1')];
      final hold = api.holdNext('feed');
      final loading = controller.start();
      await show(tester);

      expect(controller.state, CommunityState.loading);
      expect(find.text(S.tabs[3]), findsOneWidget);
      expect(find.text(S.noPosts), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      hold.complete();
      await loading;
      await tester.pump();

      expect(find.text('Other Reader'), findsOneWidget);
    },
  );

  testWidgets('unavailable shows one line and the other tabs still work', (
    tester,
  ) async {
    api.failures['feed'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    final app = await loadedApp(tester);
    await tester.pumpWidget(MyApp(controller: app, community: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text(S.tabs[3]));
    await tester.pumpAndSettle();

    expect(find.text(S.communityUnavailable), findsOneWidget);
    expect(find.text(S.noPosts), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text(S.tabs[0]));
    await tester.pumpAndSettle();

    expect(find.byType(TodayScreen), findsOneWidget);
    expect(find.byType(CommunityScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a post shows avatar, name, kind, time, card and reactions', (
    tester,
  ) async {
    final created = DateTime.now().subtract(const Duration(minutes: 5));
    api.profile = profile();
    auth.userId = 'me';
    api.feedPosts = [post('p1', name: 'Grace', avatar: 3, created: created)];

    await controller.start();
    await show(tester);

    expect(tester.getSize(find.byType(Avatar)), const Size(32, 32));
    expect(find.text('Grace'), findsOneWidget);
    expect(
      find.text('${S.kindPainting} · ${relativeTime(created, DateTime.now())}'),
      findsOneWidget,
    );
    expect(find.byType(MilestoneCard), findsOneWidget);
    for (final label in S.reactions) {
      expect(find.text(S.reactionCount(label, 0)), findsOneWidget);
    }
  });

  testWidgets('a page of codes this build cannot show is not the empty state', (
    tester,
  ) async {
    api.feedPosts = [for (var i = 1; i <= 25; i++) post('p$i')];
    api.pageOverride = FeedPage(
      posts: const [],
      rawCount: 20,
      cursor: FeedCursor(createdAt: DateTime.utc(2026, 12, 2, 12), id: 'p20'),
    );

    await controller.start();
    // Hold the refill so the empty first page is on screen while more exists.
    final hold = api.holdNext('feed');
    await show(tester);
    expect(find.text(S.noPosts), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // The feed refills by itself, and the second page has rows to show.
    hold.complete();
    await tester.pumpAndSettle();

    expect(find.text(S.noPosts), findsNothing);
    expect(find.byType(MilestoneCard), findsWidgets);
    expect(api.count('feed'), 2);
  });

  testWidgets('my reaction is a black pill and tapping it again removes it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    api.profile = profile();
    auth.userId = 'me';
    api.feedPosts = [
      post('p1', author: 'me', name: 'Grace', mine: Reaction.amen, amen: 1),
    ];

    await controller.start();
    await show(tester);

    final mine = find.bySemanticsLabel(S.reactionCount('Amen', 1));
    expect(tester.getSize(mine).height, 48);
    expect(
      tester.getSemantics(mine).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel(S.reactionCount('Well done', 0)))
          .flagsCollection
          .isSelected,
      isNot(Tristate.isTrue),
    );
    expect(
      tester
          .widget<Material>(
            find
                .ancestor(
                  of: find.text(S.reactionCount('Amen', 1)),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color,
      Palette.ink,
    );

    await tester.tap(mine);
    await tester.pump();
    await tester.pump();

    expect(api.callsOf('react').single.args['reaction'], isNull);
    expect(find.text(S.reactionCount('Amen', 0)), findsOneWidget);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel(S.reactionCount('Amen', 0)))
          .flagsCollection
          .isSelected,
      isNot(Tristate.isTrue),
    );
    semantics.dispose();
  });

  testWidgets('reaction while signed out opens sign-in', (tester) async {
    api.feedPosts = [post('p1')];

    await controller.start();
    await show(tester);

    expect(find.text(S.joinTitle), findsOneWidget);

    await tester.tap(find.text(S.reactionCount('Amen', 0)));
    await tester.pumpAndSettle();

    // The join tile stays on screen under the provider sheet.
    expect(find.text(S.joinTitle), findsNWidgets(2));
    expect(api.count('react'), 0);
    expect(auth.signIns, isEmpty);
  });

  testWidgets('joining from a reaction leaves the reaction for a second tap', (
    tester,
  ) async {
    api.feedPosts = [post('p1')];

    await controller.start();
    await show(tester);

    await tester.tap(find.text(S.reactionCount('Amen', 0)));
    await tester.pumpAndSettle();
    // The provider sheet sits over the join tile.
    expect(find.text(S.continueGoogle), findsNWidgets(2));

    await tester.tap(find.text(S.continueGoogle).last);
    await tester.pumpAndSettle();
    expect(find.text(S.profileTitle), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Grace');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.join));
    await tester.pumpAndSettle();

    expect(controller.state, CommunityState.member);
    // R29: the join is not replayed as the reaction the person meant to make.
    expect(api.count('react'), 0);
    expect(find.text(S.reactionCount('Amen', 0)), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(find.text(S.reactionCount('Amen', 0)));
    await tester.pump();
    await tester.pump();

    expect(api.callsOf('react').single.args['reaction'], Reaction.amen);
    expect(find.text(S.reactionCount('Amen', 1)), findsOneWidget);
  });

  testWidgets('a join-tile pill signs in with its own provider', (
    tester,
  ) async {
    auth.providers = const [SignInProvider.apple, SignInProvider.google];
    api.profile = profile();
    api.feedPosts = [post('p1')];

    await controller.start();
    await show(tester);
    expect(find.text(S.continueApple), findsOneWidget);

    await tester.tap(find.text(S.continueApple));
    await tester.pumpAndSettle();

    // No provider sheet: the pill's provider was used directly.
    expect(auth.signIns, [SignInProvider.apple]);
    expect(controller.state, CommunityState.member);
    expect(find.text(S.joinTitle), findsNothing);
    expect(find.text(S.continueGoogle), findsNothing);
  });

  testWidgets('a join pill starts one sign-in on a double tap', (tester) async {
    api.profile = profile();
    api.feedPosts = [post('p1')];

    await controller.start();
    await show(tester);

    final hold = auth.holdSignIn = Completer<void>();
    await tester.tap(find.text(S.continueGoogle));
    await tester.pump();
    await tester.tap(find.text(S.continueGoogle));
    await tester.pump();
    expect(auth.signIns, hasLength(1));

    hold.complete();
    await tester.pumpAndSettle();

    expect(auth.signIns, hasLength(1));
    expect(controller.state, CommunityState.member);
  });

  testWidgets('a guest is offered no post menu', (tester) async {
    api.feedPosts = [post('p1')];

    await controller.start();
    await show(tester);

    expect(controller.state, CommunityState.signedOut);
    expect(find.byIcon(Icons.more_horiz), findsNothing);
  });

  testWidgets('own post menu offers delete; others offer the two hides', (
    tester,
  ) async {
    api.profile = profile();
    auth.userId = 'me';
    api.feedPosts = [post('p1', author: 'me', name: 'Grace'), post('p2')];

    await controller.start();
    await show(tester);

    expect(tester.getSize(find.byType(IconButton).first), const Size(48, 48));
    await tester.tap(find.byIcon(Icons.more_horiz).first);
    await tester.pumpAndSettle();

    expect(find.text(S.deletePost), findsOneWidget);
    expect(find.text(S.hidePost), findsNothing);

    await tester.tap(find.text(S.deletePost));
    await tester.pumpAndSettle();
    expect(find.text(S.deletePostConfirm), findsOneWidget);
    await tester.tap(find.text(S.cancel));
    await tester.pumpAndSettle();
    expect(find.text(S.deletePostConfirm), findsNothing);
    expect(api.count('deletePost'), 0);

    await tester.tap(find.byIcon(Icons.more_horiz).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.deletePost));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.delete));
    await tester.pumpAndSettle();
    expect(api.callsOf('deletePost').single.args['postId'], 'p1');
    expect(find.text('Grace'), findsNothing);

    await tester.tap(find.byIcon(Icons.more_horiz).first);
    await tester.pumpAndSettle();

    expect(find.text(S.hidePost), findsOneWidget);
    expect(find.text(S.hidePerson('Other Reader')), findsOneWidget);
    expect(find.text(S.deletePost), findsNothing);

    await tester.tap(find.text(S.hidePost));
    await tester.pumpAndSettle();
    expect(api.callsOf('hidePost').single.args['postId'], 'p2');
    expect(find.text('Other Reader'), findsNothing);
  });

  testWidgets('hide person removes their posts from the list', (tester) async {
    api.profile = profile();
    auth.userId = 'me';
    api.feedPosts = [
      post('p1', author: 'ann', name: 'Ann'),
      post('p2', author: 'ann', name: 'Ann'),
      post('p3', author: 'bob', name: 'Bob'),
    ];

    await controller.start();
    await show(tester);

    await tester.tap(find.byIcon(Icons.more_horiz).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.hidePerson('Ann')));
    await tester.pumpAndSettle();

    expect(api.callsOf('hidePerson').single.args['userId'], 'ann');
    expect(find.text('Ann'), findsNothing);
    expect(find.text('Bob'), findsOneWidget);
  });

  testWidgets('failed reaction restores counts and shows cantReach', (
    tester,
  ) async {
    api.profile = profile();
    auth.userId = 'me';
    api.feedPosts = [
      post('p1', author: 'me', name: 'Grace', mine: Reaction.amen, amen: 1),
    ];
    await controller.start();
    await show(tester);

    api.failNext(
      'react',
      const CommunityException(CommunityFailure.unavailable),
    );
    final hold = api.holdNext('react');

    await tester.tap(find.text(S.reactionCount('Well done', 0)));
    await tester.pump();
    expect(find.text(S.reactionCount('Well done', 1)), findsOneWidget);
    expect(find.text(S.reactionCount('Amen', 0)), findsOneWidget);

    hold.complete();
    await tester.pump();
    await tester.pump();

    expect(find.text(S.reactionCount('Well done', 0)), findsOneWidget);
    expect(find.text(S.reactionCount('Amen', 1)), findsOneWidget);
    expect(find.text(S.cantReach), findsOneWidget);
  });

  testWidgets('scrolling near the end loads the next page', (tester) async {
    api.feedPosts = [
      for (var i = 0; i < 40; i++) post('p$i', code: 'goal-days:30'),
    ];
    await controller.start();
    await show(tester);
    expect(controller.posts, hasLength(20));

    final hold = api.holdNext('feed');
    for (var i = 0; i < 20 && api.count('feed') < 2; i++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1500),
      );
      await tester.pump();
    }

    expect(api.count('feed'), 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    hold.complete();
    await tester.pump();
    await tester.pump();

    expect(controller.posts, hasLength(40));
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a page of unknown posts still pages so the feed fills', (
    tester,
  ) async {
    api.feedPosts = [
      for (var i = 0; i < 20; i++)
        post('u$i', name: 'Unknown $i', code: 'painting:new-id'),
      post('k1', name: 'Known', code: 'goal-days:30'),
    ];
    await controller.start();
    await show(tester);
    await tester.pump();
    await tester.pump();

    expect(api.count('feed'), 2);
    expect(controller.posts, hasLength(21));
    expect(find.byType(MilestoneCard), findsOneWidget);
    expect(find.text('Known'), findsOneWidget);
  });

  testWidgets('a failed loadMore shows cantReach once, not in a loop', (
    tester,
  ) async {
    api.feedPosts = [
      for (var i = 0; i < 40; i++) post('p$i', code: 'goal-days:30'),
    ];
    await controller.start();
    await show(tester);

    api.failNext(
      'feed',
      const CommunityException(CommunityFailure.unavailable),
    );
    for (var i = 0; i < 20 && api.count('feed') < 2; i++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1500),
      );
      await tester.pump();
    }
    await tester.pump();

    expect(find.text(S.cantReach), findsOneWidget);
    expect(api.count('feed'), 2);

    for (var i = 0; i < 3; i++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -300),
      );
      await tester.pump();
    }

    expect(api.count('feed'), 2);
    expect(controller.posts, hasLength(20));
  });

  testWidgets('pulling down refreshes the feed from the top', (tester) async {
    api.feedPosts = [post('p1')];
    await controller.start();
    await show(tester);
    expect(api.count('feed'), 1);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(api.count('feed'), 2);
    expect(api.callsOf('feed').last.args['before'], isNull);
  });

  testWidgets('a failed refresh shows only the unavailable line and recovers', (
    tester,
  ) async {
    api.feedPosts = [post('p1')];
    await controller.start();
    await show(tester);
    expect(find.byType(MilestoneCard), findsOneWidget);

    api.failNext(
      'feed',
      const CommunityException(CommunityFailure.unavailable),
    );
    await pull(tester);

    expect(controller.state, CommunityState.unavailable);
    expect(find.text(S.communityUnavailable), findsOneWidget);
    expect(find.byType(MilestoneCard), findsNothing);
    expect(find.text('Other Reader'), findsNothing);

    await pull(tester);

    expect(controller.state, CommunityState.signedOut);
    expect(find.byType(MilestoneCard), findsOneWidget);
  });

  testWidgets('an unknown code from a newer app is not shown', (tester) async {
    api.feedPosts = [
      post('p1', name: 'Newer App', code: 'verse:1'),
      post('p2', name: 'Known', code: 'goal-days:7'),
    ];

    await controller.start();
    await show(tester);

    expect(find.text('Newer App'), findsNothing);
    expect(find.text('Known'), findsOneWidget);
    expect(find.byType(MilestoneCard), findsOneWidget);
    expect(find.text(S.days(7)), findsOneWidget);
  });

  testWidgets('unknown values under a known kind are not shown', (
    tester,
  ) async {
    api.feedPosts = [
      post('p1', name: 'New Painting', code: 'painting:new-id'),
      post('p2', name: 'New Set', code: 'set:new-id'),
      post('p3', name: 'New Days', code: 'goal-days:2'),
      post('p4', name: 'New Hours', code: 'hours:7'),
      post('p5', name: 'Known', code: 'goal-days:7'),
    ];

    await controller.start();
    await show(tester);

    for (final name in ['New Painting', 'New Set', 'New Days', 'New Hours']) {
      expect(find.text(name), findsNothing);
    }
    expect(find.byType(MilestoneCard), findsOneWidget);
    expect(find.text('Known'), findsOneWidget);
  });

  testWidgets('MilestoneCard without album shows a complete painting', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 320,
              child: MilestoneCard(code: 'painting:seed'),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.widget<PaintingView>(find.byType(PaintingView)).state.complete,
      isTrue,
    );
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('community tab stays private at 320 dp and ${scale}x text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = await loadedApp(tester);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: MyApp(controller: app),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.tabs[3]));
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
      expect(find.text(S.communityUnavailable), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(S.communityUnavailable)).style?.color,
        Palette.muted,
      );
      expect(find.text(S.noPosts), findsNothing);
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join(' ');
      expect(
        texts,
        isNot(
          matches(RegExp(r'\d|minutes|goal|piece|share', caseSensitive: false)),
        ),
      );
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('community feed fits 320 dp and ${scale}x text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      api.profile = profile();
      auth.userId = 'me';
      api.feedPosts = [
        post('p1', code: 'painting:seed'),
        post('p2', code: 'set:peace'),
        post('p3', code: 'goal-days:30'),
        post(
          'p4',
          author: 'me',
          name: 'Grace',
          code: 'hours:10',
          mine: Reaction.amen,
          amen: 1,
        ),
      ];
      await controller.start();
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: MaterialApp(
            theme: editorialTheme,
            home: Scaffold(body: CommunityScreen(controller: controller)),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(MilestoneCard), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    });
  }
}
