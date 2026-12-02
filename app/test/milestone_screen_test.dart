import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_auth.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/domain/album.dart';
import 'package:bible_reminder/screens/milestone_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_community.dart';

void main() {
  late FakeCommunityApi api;
  late FakeCommunityAuth auth;

  setUp(() {
    api = FakeCommunityApi();
    auth = FakeCommunityAuth();
  });

  CommunityController newController() {
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);
    return controller;
  }

  Profile profile() => const Profile(
    id: 'me',
    name: 'Grace',
    avatar: 2,
    isAdmin: false,
    nameLocked: false,
    nameChangedAt: null,
  );

  /// A started controller signed in with an account on the server.
  Future<CommunityController> member({Set<String> posted = const {}}) async {
    auth.userId = 'me';
    api.profile = profile();
    api.postCodes = {...posted};
    final controller = newController();
    await controller.start();
    return controller;
  }

  /// Tall enough that the card and its pill are on screen.
  Future<void> show(WidgetTester tester, CommunityController community) async {
    tester.view.physicalSize = const Size(480, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: editorialTheme,
        home: MilestoneScreen(
          code: 'painting:seed',
          album: Album.evaluate(240 * 60, {}),
          community: community,
        ),
      ),
    );
  }

  testWidgets('milestone screen shares once and then shows Shared', (
    tester,
  ) async {
    final controller = await member();
    await show(tester, controller);
    expect(find.text(S.share), findsOneWidget);

    final hold = api.holdNext('createPost');
    await tester.tap(find.text(S.share));
    await tester.pump();
    // A second tap while the post is in flight starts nothing.
    await tester.tap(find.text(S.share), warnIfMissed: false);
    await tester.pump();
    expect(api.count('createPost'), 1);

    hold.complete();
    await tester.pumpAndSettle();

    expect(api.callsOf('createPost').single.args['code'], 'painting:seed');
    expect(find.text(S.shared), findsOneWidget);
    expect(find.text(S.share), findsNothing);
  });

  testWidgets('a share held for one account does not hold the next', (
    tester,
  ) async {
    final controller = await member();
    await show(tester, controller);
    final hold = api.holdNext('createPost');
    await tester.tap(find.text(S.share));
    await tester.pump();

    // Another account signs in while the first account's share is out.
    auth.signedInAs('b');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text(S.share));
    await tester.pump();
    expect(api.callsOf('createPost').map((c) => c.caller), ['me', 'b']);

    hold.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('already posted milestone shows Shared disabled', (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = await member(posted: {'painting:seed'});
    await show(tester, controller);

    expect(find.text(S.shared), findsOneWidget);
    expect(find.text(S.share), findsNothing);
    final shared = find.bySemanticsLabel(S.shared);
    expect(
      tester.getSemantics(shared),
      isSemantics(
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
        label: S.shared,
      ),
    );

    await tester.tap(find.text(S.shared), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(api.count('createPost'), 0);
    semantics.dispose();
  });

  testWidgets('a failed share keeps Share and shows cantReach', (tester) async {
    final controller = await member();
    await show(tester, controller);
    api.failNext(
      'createPost',
      const CommunityException(CommunityFailure.unavailable),
    );

    await tester.tap(find.text(S.share));
    await tester.pumpAndSettle();

    expect(find.text(S.cantReach), findsOneWidget);
    expect(find.text(S.share), findsOneWidget);
    expect(find.text(S.shared), findsNothing);
  });

  testWidgets('an unavailable first page shows cantReach', (tester) async {
    api.failures['feed'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    final controller = newController();
    await show(tester, controller);
    expect(controller.state, CommunityState.loading);

    await tester.tap(find.text(S.share));
    await tester.pumpAndSettle();

    expect(find.text(S.cantReach), findsOneWidget);
    expect(find.text(S.communityUnavailable), findsNothing);
    expect(api.count('createPost'), 0);
  });

  testWidgets('a Share tap retries a Community start that failed', (
    tester,
  ) async {
    api.failures['feed'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    final controller = newController();
    await show(tester, controller);

    await tester.tap(find.text(S.share));
    await tester.pumpAndSettle();
    expect(find.text(S.cantReach), findsOneWidget);
    expect(controller.state, CommunityState.unavailable);
    expect(api.count('feed'), 1);
    expect(api.count('createPost'), 0);

    // The server is back, and the person taps Share again without opening the
    // Community tab.
    api.failures.clear();
    auth.userId = 'me';
    api.profile = profile();
    await tester.tap(find.text(S.share));
    await tester.pumpAndSettle();

    expect(api.count('feed'), 2);
    expect(controller.state, CommunityState.member);
    expect(api.callsOf('createPost').single.args['code'], 'painting:seed');
  });

  testWidgets('opening the page makes no call before a tap', (tester) async {
    final controller = newController();
    await show(tester, controller);

    expect(api.calls, isEmpty);
    expect(controller.state, CommunityState.loading);
    expect(find.text(S.share), findsOneWidget);
  });

  testWidgets('a signedOut share failure ends the session silently', (
    tester,
  ) async {
    final controller = await member();
    await show(tester, controller);
    api.failNext(
      'createPost',
      const CommunityException(CommunityFailure.signedOut),
    );

    await tester.tap(find.text(S.share));
    await tester.pumpAndSettle();

    expect(controller.state, CommunityState.signedOut);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text(S.cantReach), findsNothing);
  });

  testWidgets('no Share button when Community is unconfigured', (tester) async {
    final controller = CommunityController.unconfigured();
    addTearDown(controller.dispose);
    await show(tester, controller);

    expect(find.text(S.share), findsNothing);
    expect(find.text(S.shared), findsNothing);
  });

  testWidgets('joining from Share leaves the share for a second tap', (
    tester,
  ) async {
    final controller = newController();
    await controller.start();
    expect(controller.state, CommunityState.signedOut);
    await show(tester, controller);

    await tester.tap(find.text(S.share));
    await tester.pumpAndSettle();
    expect(find.text(S.continueGoogle), findsOneWidget);
    expect(api.count('createPost'), 0);

    await tester.tap(find.text(S.continueGoogle));
    await tester.pumpAndSettle();
    expect(find.text(S.profileTitle), findsOneWidget);
    expect(api.count('createPost'), 0);

    await tester.enterText(find.byType(TextField), 'Grace');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.join));
    await tester.pumpAndSettle();

    expect(auth.signIns, [SignInProvider.google]);
    expect(find.text(S.profileTitle), findsNothing);
    // R29: a join is not replayed as the post the person meant to make.
    expect(api.count('createPost'), 0);
    expect(find.text(S.share), findsOneWidget);
    expect(find.text(S.shared), findsNothing);
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(find.text(S.share));
    await tester.pumpAndSettle();

    expect(api.callsOf('createPost').single.args['code'], 'painting:seed');
    expect(find.text(S.shared), findsOneWidget);
  });
}
