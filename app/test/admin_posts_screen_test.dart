import 'dart:async';

import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/screens/admin_posts_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_community.dart';

AdminPost adminPost(
  String id, {
  String author = 'u1',
  String name = 'Grace',
  String code = 'goal-days:7',
  bool hidden = false,
  int hiddenBy = 0,
  bool locked = false,
}) => AdminPost(
  id: id,
  authorId: author,
  authorName: name,
  code: code,
  createdAt: DateTime.now(),
  hiddenByAdmin: hidden,
  hiddenBy: hiddenBy,
  authorNameLocked: locked,
);

void main() {
  late FakeCommunityApi api;
  late FakeCommunityAuth auth;

  setUp(() {
    api = FakeCommunityApi();
    auth = FakeCommunityAuth();
  });

  /// Pushes the screen from a host page, the way Settings opens it, so a
  /// revoked admin can be seen going back.
  Future<CommunityController> show(
    WidgetTester tester, {
    bool settle = true,
  }) async {
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: editorialTheme,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AdminPostsScreen(community: controller),
                  ),
                ),
                child: const Text('open admin posts'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open admin posts'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
    return controller;
  }

  Future<void> openMenu(WidgetTester tester, {int row = 0}) async {
    await tester.tap(find.byIcon(Icons.more_horiz).at(row));
    await tester.pumpAndSettle();
  }

  /// Pumps a few frames without settling: the page spinner never stops while a
  /// request is held, so `pumpAndSettle` would wait for good.
  Future<void> pumpFor(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// Back to the first row, which a held request can push far above.
  Future<void> scrollToTop(WidgetTester tester) async {
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, 30000),
    );
    await pumpFor(tester);
  }

  /// Loads 60 rows, holds the second page and opens the Delete confirmation on
  /// the first row while that page is still on its way. The page then fails
  /// with [failure] when the returned completer is completed.
  Future<Completer<void>> deleteConfirmOverHeldPage(
    WidgetTester tester,
    CommunityFailure failure,
  ) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api.adminFeed = [
      for (var i = 0; i < 60; i++) adminPost('p$i', name: 'Reader $i'),
    ];
    await show(tester);

    final pageHold = api.holdNext('adminPosts');
    api.failures['adminPosts'] = CommunityException(failure);
    for (var i = 0; i < 20 && api.count('adminPosts') < 2; i++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1500),
      );
      await tester.pump();
    }
    expect(api.count('adminPosts'), 2);

    await scrollToTop(tester);
    await tester.tap(find.byIcon(Icons.more_horiz).first);
    await pumpFor(tester);
    await tester.tap(find.text(S.delete));
    await pumpFor(tester);
    expect(find.text(S.deletePostConfirm), findsOneWidget);
    return pageHold;
  }

  testWidgets('lists posts with hidden counts and state', (tester) async {
    final semantics = tester.ensureSemantics();
    api.adminFeed = [
      adminPost('p1', name: 'Grace', hiddenBy: 3, code: 'painting:sparrow'),
      adminPost(
        'p2',
        author: 'u2',
        name: 'Ada',
        hidden: true,
        hiddenBy: 1,
        locked: true,
      ),
      // A newer build posts a code this one cannot name; the admin still sees
      // the row it has to moderate.
      adminPost('p3', author: 'u3', name: 'Ruth', code: 'painting:rainbow'),
    ];
    await show(tester);

    expect(find.text(S.allPosts), findsOneWidget);
    expect(
      find.textContaining('${S.completed('The Sparrows')} · ${S.kindPainting}'),
      findsOneWidget,
    );
    expect(
      find.textContaining('${S.days(7)} · ${S.kindMilestone}'),
      findsOneWidget,
    );
    expect(
      find.textContaining('${S.hiddenBy(3)} · ${S.visible}'),
      findsOneWidget,
    );
    expect(find.textContaining(S.hiddenBy(3)), findsOneWidget);
    expect(
      find.textContaining('${S.hiddenBy(1)} · ${S.hiddenState}'),
      findsOneWidget,
    );
    expect(find.text('painting:rainbow'), findsOneWidget);
    expect(api.callsOf('adminPosts').single.args, {
      'sort': AdminSort.newest,
      'offset': 0,
      'limit': 50,
    });

    // Both targets are at least 48dp.
    expect(
      tester.getSize(find.bySemanticsLabel(S.newest)).height,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester
          .getSize(
            find.ancestor(
              of: find.byIcon(Icons.more_horiz).first,
              matching: find.byType(IconButton),
            ),
          )
          .height,
      greaterThanOrEqualTo(48),
    );
    semantics.dispose();
  });

  testWidgets('a locked author has no Lock name item', (tester) async {
    api.adminFeed = [adminPost('p1', locked: true)];
    await show(tester);

    await openMenu(tester);
    expect(find.text(S.hide), findsOneWidget);
    expect(find.text(S.resetName), findsOneWidget);
    expect(find.text(S.lockName), findsNothing);
  });

  testWidgets('most hidden sort asks the API for mostHidden', (tester) async {
    api.adminFeed = [adminPost('p1')];
    await show(tester);
    expect(api.callsOf('adminPosts').single.args['sort'], AdminSort.newest);

    await tester.tap(find.text(S.mostHidden));
    await tester.pumpAndSettle();

    expect(api.callsOf('adminPosts').last.args['sort'], AdminSort.mostHidden);
    expect(api.callsOf('adminPosts').last.args['offset'], 0);
  });

  testWidgets('hide toggles to Unhide in place', (tester) async {
    api.adminFeed = [adminPost('p1', hiddenBy: 2)];
    await show(tester);

    await openMenu(tester);
    await tester.tap(find.text(S.hide));
    await tester.pumpAndSettle();

    expect(api.callsOf('adminSetHidden').single.args, {
      'postId': 'p1',
      'hidden': true,
    });
    expect(
      find.textContaining('${S.hiddenBy(2)} · ${S.hiddenState}'),
      findsOneWidget,
    );

    await openMenu(tester);
    expect(find.text(S.unhide), findsOneWidget);
    expect(find.text(S.hide), findsNothing);
  });

  testWidgets('delete asks first and removes the row', (tester) async {
    api.adminFeed = [
      adminPost('p1', name: 'Grace'),
      adminPost('p2', name: 'Ada'),
    ];
    await show(tester);

    await openMenu(tester);
    await tester.tap(find.text(S.delete));
    await tester.pumpAndSettle();

    expect(find.text(S.deletePostConfirm), findsOneWidget);
    expect(api.count('adminDeletePost'), 0);

    await tester.tap(find.widgetWithText(TextButton, S.delete));
    await tester.pumpAndSettle();

    expect(api.callsOf('adminDeletePost').single.args['postId'], 'p1');
    expect(find.textContaining('Grace'), findsNothing);
    expect(find.textContaining('Ada'), findsOneWidget);
  });

  testWidgets('reset name updates every row by that author', (tester) async {
    api.adminFeed = [
      adminPost('p1', name: 'Grace'),
      adminPost('p2', name: 'Grace'),
      adminPost('p3', author: 'u2', name: 'Ada'),
    ];
    await show(tester);

    await openMenu(tester, row: 1);
    await tester.tap(find.text(S.resetName));
    await tester.pumpAndSettle();

    expect(api.callsOf('adminResetName').single.args, {
      'userId': 'u1',
      'lock': false,
    });
    expect(find.textContaining('Reader 4821'), findsNWidgets(2));
    expect(find.textContaining('Grace'), findsNothing);
    expect(find.textContaining('Ada'), findsOneWidget);
  });

  testWidgets('lock asks first', (tester) async {
    api.adminFeed = [adminPost('p1', name: 'Grace')];
    await show(tester);

    await openMenu(tester);
    await tester.tap(find.text(S.lockName));
    await tester.pumpAndSettle();

    expect(find.text(S.lockConfirm), findsOneWidget);
    expect(api.count('adminResetName'), 0);

    await tester.tap(find.widgetWithText(TextButton, S.lockName));
    await tester.pumpAndSettle();

    expect(api.callsOf('adminResetName').single.args, {
      'userId': 'u1',
      'lock': true,
    });
    expect(find.textContaining('Reader 4821'), findsOneWidget);

    // The locked author can no longer be locked again.
    await openMenu(tester);
    expect(find.text(S.resetName), findsOneWidget);
    expect(find.text(S.lockName), findsNothing);
  });

  testWidgets('double tap on an action sends one call', (tester) async {
    api.adminFeed = [adminPost('p1')];
    final hold = api.holdNext('adminSetHidden');
    await show(tester);

    await openMenu(tester);
    await tester.tap(find.text(S.hide));
    await tester.pump();

    expect(api.count('adminSetHidden'), 1);

    // The row's menu stays shut while its action runs.
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(S.resetName), findsNothing);
    await tester.tap(find.byIcon(Icons.more_horiz), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(S.resetName), findsNothing);
    expect(api.count('adminSetHidden'), 1);

    hold.complete();
    await tester.pumpAndSettle();
    expect(
      find.textContaining('${S.hiddenBy(0)} · ${S.hiddenState}'),
      findsOneWidget,
    );
  });

  testWidgets('notAllowed pops back to Settings', (tester) async {
    auth.userId = 'me';
    api.failures['adminPosts'] = const CommunityException(
      CommunityFailure.notAllowed,
    );
    await show(tester);

    expect(find.byType(AdminPostsScreen), findsNothing);
    expect(find.text(S.cantReach), findsNothing);
    expect(find.text('open admin posts'), findsOneWidget);
  });

  testWidgets('another account closes All posts before its page lands', (
    tester,
  ) async {
    auth.userId = 'me';
    api.adminFeed = [adminPost('p0', name: 'Hidden Reader')];
    final page = api.holdNext('adminPosts');
    final controller = await show(tester, settle: false);
    await controller.start();

    // The admin list belongs to the account that opened it.
    auth.signedInAs('b');
    await tester.pumpAndSettle();
    expect(find.byType(AdminPostsScreen), findsNothing);

    page.complete();
    await tester.pumpAndSettle();
    expect(find.text('Hidden Reader'), findsNothing);
    expect(api.count('adminPosts'), 1);
  });

  testWidgets('a page that fails while the screen closes reports nothing', (
    tester,
  ) async {
    auth.userId = 'me';
    final page = api.holdNext('adminPosts');
    final controller = await show(tester, settle: false);
    await controller.start();

    auth.signedInAs('b');
    await tester.pump();
    // The screen is on its way out when the old page fails.
    api.failNext(
      'adminPosts',
      const CommunityException(CommunityFailure.unavailable),
    );
    page.complete();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(AdminPostsScreen), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a revoked page still closes after a sort switch', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api.adminFeed = [
      for (var i = 0; i < 60; i++) adminPost('p$i', name: 'Reader $i'),
    ];
    await show(tester);

    // The second page is on its way and will report a revoked admin.
    final pageHold = api.holdNext('adminPosts');
    for (var i = 0; i < 20 && api.count('adminPosts') < 2; i++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1500),
      );
      await tester.pump();
    }
    expect(api.count('adminPosts'), 2);
    api.failNext(
      'adminPosts',
      const CommunityException(CommunityFailure.notAllowed),
    );

    // The sort changes, which makes that page obsolete.
    await scrollToTop(tester);
    await tester.tap(find.text(S.mostHidden));
    await pumpFor(tester);

    pageHold.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AdminPostsScreen), findsNothing);
    // The page queued by the sort switch never runs for the leaving screen.
    expect(api.count('adminPosts'), 2);
  });

  testWidgets('paging continues from the offset left after a delete', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api.adminFeed = [
      for (var i = 0; i < 60; i++) adminPost('p$i', name: 'Reader $i'),
    ];
    await show(tester);
    expect(api.callsOf('adminPosts').single.args['limit'], 50);

    await openMenu(tester);
    await tester.tap(find.text(S.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, S.delete));
    await tester.pumpAndSettle();

    for (var i = 0; i < 20 && api.count('adminPosts') < 2; i++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1500),
      );
      await tester.pump();
    }

    expect(api.count('adminPosts'), 2);
    expect(api.callsOf('adminPosts').last.args['offset'], 49);
    expect(find.textContaining('Reader 59'), findsOneWidget);
  });

  testWidgets('a revoked admin closes the confirm and the screen', (
    tester,
  ) async {
    auth.userId = 'me';
    final pageHold = await deleteConfirmOverHeldPage(
      tester,
      CommunityFailure.notAllowed,
    );

    pageHold.complete();
    await pumpFor(tester);

    expect(find.text(S.deletePostConfirm), findsNothing);
    expect(find.byType(AdminPostsScreen), findsNothing);
    expect(find.text('open admin posts'), findsOneWidget);
  });

  testWidgets('a delete queued behind a revoking page is never sent', (
    tester,
  ) async {
    auth.userId = 'me';
    final pageHold = await deleteConfirmOverHeldPage(
      tester,
      CommunityFailure.notAllowed,
    );
    await tester.tap(find.widgetWithText(TextButton, S.delete));
    await pumpFor(tester);

    pageHold.complete();
    await pumpFor(tester);

    expect(find.byType(AdminPostsScreen), findsNothing);
    expect(api.count('adminDeletePost'), 0);
  });

  testWidgets('a delete queued before leaving the screen is never sent', (
    tester,
  ) async {
    auth.userId = 'me';
    final pageHold = await deleteConfirmOverHeldPage(
      tester,
      CommunityFailure.unavailable,
    );
    await tester.tap(find.widgetWithText(TextButton, S.delete));
    await pumpFor(tester);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await pumpFor(tester);
    expect(find.byType(AdminPostsScreen), findsNothing);

    pageHold.complete();
    await pumpFor(tester);

    expect(api.count('adminDeletePost'), 0);
  });

  testWidgets('a lost session closes the confirm and the screen', (
    tester,
  ) async {
    auth.userId = 'me';
    final pageHold = await deleteConfirmOverHeldPage(
      tester,
      CommunityFailure.signedOut,
    );

    pageHold.complete();
    await pumpFor(tester);

    expect(find.text(S.deletePostConfirm), findsNothing);
    expect(find.byType(AdminPostsScreen), findsNothing);
    expect(auth.signOuts, 1);
  });

  testWidgets('a failed first page says Cant reach and keeps the line', (
    tester,
  ) async {
    api.failures['adminPosts'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    await show(tester);

    // The SnackBar and the line on the page.
    expect(find.text(S.cantReach), findsNWidgets(2));

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(S.cantReach), findsOneWidget);
  });

  testWidgets('a delete queued before a page moves the page back one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api.adminFeed = [
      for (var i = 0; i < 60; i++) adminPost('p$i', name: 'Reader $i'),
    ];
    await show(tester);

    final deleteHold = api.holdNext('adminDeletePost');
    await openMenu(tester);
    await tester.tap(find.text(S.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, S.delete));
    await pumpFor(tester);
    expect(api.count('adminDeletePost'), 1);

    // The page waits for the delete instead of reading the old offset.
    for (var i = 0; i < 20 && api.count('adminPosts') == 1; i++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1500),
      );
      await tester.pump();
    }
    expect(api.count('adminPosts'), 1);

    final pageHold = api.holdNext('adminPosts');
    deleteHold.complete();
    await pumpFor(tester);
    expect(api.count('adminPosts'), 2);
    expect(find.textContaining('Reader 0'), findsNothing);

    pageHold.complete();
    await pumpFor(tester);

    expect(api.callsOf('adminPosts').last.args['offset'], 49);
    expect(find.textContaining('Reader 50'), findsOneWidget);
    expect(find.textContaining('Reader 59'), findsOneWidget);
  });

  testWidgets('a reset after a page in flight renames its rows too', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api.adminFeed = [
      adminPost('p0', name: 'Grace'),
      for (var i = 1; i < 60; i++)
        i == 55
            ? adminPost('p$i', name: 'Grace')
            : adminPost('p$i', author: 'a$i', name: 'Reader $i'),
    ];
    await show(tester);

    final pageHold = api.holdNext('adminPosts');
    for (var i = 0; i < 20 && api.count('adminPosts') < 2; i++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1500),
      );
      await tester.pump();
    }
    expect(api.count('adminPosts'), 2);

    // Reset the author while their later page is still in flight.
    await scrollToTop(tester);
    await tester.tap(find.byIcon(Icons.more_horiz).first);
    await pumpFor(tester);
    await tester.tap(find.text(S.resetName));
    await pumpFor(tester);
    expect(api.count('adminResetName'), 0);

    pageHold.complete();
    await pumpFor(tester);

    expect(api.count('adminResetName'), 1);
    expect(find.textContaining('Grace'), findsNothing);
    expect(find.textContaining('Reader 4821'), findsNWidgets(2));
  });

  testWidgets('a delete that outlives a sort switch keeps the new offset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api.adminFeed = [
      for (var i = 0; i < 60; i++) adminPost('p$i', name: 'Reader $i'),
    ];
    await show(tester);

    final deleteHold = api.holdNext('adminDeletePost');
    await openMenu(tester);
    await tester.tap(find.text(S.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, S.delete));
    await pumpFor(tester);
    expect(api.count('adminDeletePost'), 1);

    await tester.tap(find.text(S.mostHidden));
    await tester.pump();
    deleteHold.complete();
    await pumpFor(tester);

    expect(api.callsOf('adminPosts').last.args['sort'], AdminSort.mostHidden);
    expect(find.textContaining('Reader 0'), findsNothing);

    // The new sort did not inherit the old delete's offset.
    for (var i = 0; i < 20 && api.count('adminPosts') < 3; i++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1500),
      );
      await tester.pump();
    }
    expect(api.count('adminPosts'), 3);
    expect(api.callsOf('adminPosts').last.args['offset'], 50);
  });

  testWidgets('320 dp at 2.0x has no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    api.adminFeed = [
      adminPost('p1', name: 'Bartholomew', hiddenBy: 12, hidden: true),
      adminPost('p2', author: 'u2', name: 'Ada'),
    ];
    await show(tester);

    expect(tester.takeException(), isNull);
    expect(find.text(S.allPosts), findsOneWidget);
    expect(find.text(S.mostHidden), findsOneWidget);
    expect(find.textContaining(S.hiddenBy(12)), findsOneWidget);

    // The menu and both confirmations fit too.
    await tester.ensureVisible(find.byIcon(Icons.more_horiz).first);
    await tester.pumpAndSettle();
    await openMenu(tester);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text(S.delete));
    await tester.pumpAndSettle();
    expect(find.text(S.deletePostConfirm), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(TextButton, S.cancel));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byIcon(Icons.more_horiz).first);
    await tester.pumpAndSettle();
    await openMenu(tester);
    await tester.tap(find.text(S.lockName));
    await tester.pumpAndSettle();
    expect(find.text(S.lockConfirm), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
