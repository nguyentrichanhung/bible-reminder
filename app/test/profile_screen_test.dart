import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_auth.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/screens/community_gate.dart';
import 'package:bible_reminder/screens/profile_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/format.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:bible_reminder/ui/widgets/avatar.dart';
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

  /// Signed in with an account already on the server.
  Future<CommunityController> member({
    String name = 'Grace',
    int avatar = 2,
    bool locked = false,
  }) async {
    auth.userId = 'me';
    api.profile = Profile(
      id: 'me',
      name: name,
      avatar: avatar,
      isAdmin: false,
      nameLocked: locked,
      nameChangedAt: null,
    );
    final controller = newController();
    await controller.start();
    return controller;
  }

  /// Signed in without a profile yet: the first join.
  Future<CommunityController> joining() async {
    final controller = newController();
    await controller.start();
    await controller.signIn(SignInProvider.google);
    return controller;
  }

  Widget app(Widget home) =>
      // A fresh key per pump, so a pushed profile from the previous case is not
      // reused by the next one.
      MaterialApp(key: UniqueKey(), theme: editorialTheme, home: home);

  /// Pushes the profile screen from a first page and records what it pops.
  Future<ValueNotifier<bool?>> openProfile(
    WidgetTester tester,
    CommunityController controller,
  ) async {
    final result = ValueNotifier<bool?>(null);
    addTearDown(result.dispose);
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result.value = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => ProfileScreen(controller: controller),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  /// A screen that calls [ensureMember] the way a screen does before an action.
  Future<ValueNotifier<bool?>> openGate(
    WidgetTester tester,
    CommunityController controller,
  ) async {
    final result = ValueNotifier<bool?>(null);
    addTearDown(result.dispose);
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result.value = await ensureMember(context, controller);
              },
              child: const Text('act'),
            ),
          ),
        ),
      ),
    );
    return result;
  }

  FilledButton button(WidgetTester tester, String label) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, label));

  testWidgets('join is disabled until 2 to 24 code points', (tester) async {
    final controller = await joining();
    await openProfile(tester, controller);

    bool enabled() => button(tester, S.join).onPressed != null;

    expect(enabled(), isFalse);
    await tester.enterText(find.byType(TextField), ' G ');
    await tester.pump();
    expect(find.text('1/24'), findsOneWidget);
    expect(enabled(), isFalse);

    await tester.enterText(find.byType(TextField), 'Grace');
    await tester.pump();
    expect(enabled(), isTrue);

    await tester.enterText(find.byType(TextField), 'Grace${'🙂' * 20}');
    await tester.pump();
    expect(find.text('25/24'), findsOneWidget);
    expect(enabled(), isFalse);

    await tester.enterText(find.byType(TextField), 'Grace${'🙂' * 19}');
    await tester.pump();
    expect(find.text('24/24'), findsOneWidget);
    expect(enabled(), isTrue);
  });

  testWidgets('server name errors show inline', (tester) async {
    final retryAt = DateTime.utc(2027, 1, 5);
    final cases = [
      (CommunityFailure.nameNotAllowed, S.nameNotAllowed),
      (CommunityFailure.nameTooSoon, S.nameTooSoon(monthDay(retryAt))),
      (CommunityFailure.nameLocked, S.nameLocked),
    ];
    for (final (failure, message) in cases) {
      api = FakeCommunityApi();
      auth = FakeCommunityAuth();
      final controller = await member();
      api.failures['setProfile'] = CommunityException(
        failure,
        retryAt: retryAt,
      );
      await openProfile(tester, controller);

      await tester.tap(find.widgetWithText(FilledButton, S.save));
      await tester.pumpAndSettle();

      expect(find.text(message), findsOneWidget, reason: '$failure');
      expect(find.text(S.profileTitle), findsOneWidget, reason: '$failure');
    }
  });

  testWidgets('locked name is read-only but the picture still saves', (
    tester,
  ) async {
    final controller = await member(locked: true);
    final result = await openProfile(tester, controller);

    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(find.text(S.nameLocked), findsOneWidget);

    await tester.tap(find.byType(Avatar).at(3));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();

    expect(api.callsOf('setProfile').single.args, {
      'name': 'Grace',
      'avatar': 3,
    });
    expect(result.value, isTrue);
  });

  testWidgets('an admin lock during the session locks the server name', (
    tester,
  ) async {
    final controller = await member();
    final result = await openProfile(tester, controller);
    // An admin reset and lock lands while this screen is open, so the name it
    // started with is stale.
    api.profile = Profile(
      id: 'me',
      name: 'Reader 1234',
      avatar: 2,
      isAdmin: false,
      nameLocked: true,
      nameChangedAt: null,
    );
    api.failures['setProfile'] = const CommunityException(
      CommunityFailure.nameLocked,
    );

    await tester.enterText(find.byType(TextField), 'Grace2');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(find.text('Reader 1234'), findsOneWidget);
    expect(find.text(S.nameLocked), findsOneWidget);

    api.failures.remove('setProfile');
    await tester.tap(find.byType(Avatar).at(3));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();

    expect(api.callsOf('setProfile').last.args, {
      'name': 'Reader 1234',
      'avatar': 3,
    });
    expect(result.value, isTrue);
  });

  testWidgets('a failed picture save keeps the locked message', (tester) async {
    final controller = await member(locked: true);
    await openProfile(tester, controller);
    expect(find.text(S.nameLocked), findsOneWidget);
    api.failures['setProfile'] = const CommunityException(
      CommunityFailure.unavailable,
    );

    await tester.tap(find.byType(Avatar).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();

    expect(find.text(S.nameLocked), findsOneWidget);
    expect(find.text(S.cantReach), findsOneWidget);
  });

  testWidgets('a revoked save closes the editor without a message', (
    tester,
  ) async {
    final controller = await member();
    final result = await openProfile(tester, controller);
    api.failures['setProfile'] = const CommunityException(
      CommunityFailure.signedOut,
    );

    await tester.enterText(find.byType(TextField), 'Ruth');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();

    expect(find.byType(ProfileScreen), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(result.value, isNull);
  });

  testWidgets('another account closes the editor and its save lands nowhere', (
    tester,
  ) async {
    final controller = await member();
    final result = await openProfile(tester, controller);
    final hold = api.holdNext('setProfile');
    await tester.enterText(find.byType(TextField), 'Ruth');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pump();

    // The editor belongs to the account that opened it.
    api.profile = null;
    auth.signedInAs('b');
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsNothing);

    hold.complete();
    await tester.pumpAndSettle();
    expect(result.value, isNull);
    expect(controller.profile, isNull);
    expect(api.callsOf('setProfile').single.caller, 'me');
  });

  testWidgets('a double tap saves once', (tester) async {
    final controller = await member();
    await openProfile(tester, controller);
    final hold = api.holdNext('setProfile');

    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pump();

    expect(api.count('setProfile'), 1);
    hold.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a failed reload is retried on the next save', (tester) async {
    final controller = await member();
    final result = await openProfile(tester, controller);
    api.profile = Profile(
      id: 'me',
      name: 'Reader 1234',
      avatar: 2,
      isAdmin: false,
      nameLocked: true,
      nameChangedAt: null,
    );
    api.failures['setProfile'] = const CommunityException(
      CommunityFailure.nameLocked,
    );
    api.failures['myProfile'] = const CommunityException(
      CommunityFailure.unavailable,
    );

    await tester.tap(find.byType(Avatar).at(3));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();

    expect(find.text(S.cantReach), findsOneWidget);
    expect(find.text('Grace'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);

    api.failures
      ..remove('setProfile')
      ..remove('myProfile');
    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();

    expect(api.callsOf('setProfile').last.args, {
      'name': 'Reader 1234',
      'avatar': 3,
    });
    expect(result.value, isTrue);
  });

  testWidgets('a second failed reload saves nothing', (tester) async {
    final controller = await member();
    final result = await openProfile(tester, controller);
    api.profile = Profile(
      id: 'me',
      name: 'Reader 1234',
      avatar: 2,
      isAdmin: false,
      nameLocked: true,
      nameChangedAt: null,
    );
    api.failures['setProfile'] = const CommunityException(
      CommunityFailure.nameLocked,
    );
    api.failures['myProfile'] = const CommunityException(
      CommunityFailure.unavailable,
    );

    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();
    expect(find.text(S.cantReach), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, S.save));
    await tester.pumpAndSettle();

    // start, then one load per save attempt.
    expect(api.count('myProfile'), 3);
    expect(api.count('setProfile'), 1);
    expect(result.value, isNull);
    expect(find.text(S.cantReach), findsOneWidget);
  });

  testWidgets('avatar targets are 48dp and announce Picture n', (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = await member(avatar: 2);
    await openProfile(tester, controller);

    for (var i = 0; i < Avatar.count; i++) {
      final cell = find.bySemanticsLabel(S.avatarLabel(i));
      expect(cell, findsOneWidget, reason: '${i + 1}');
      final size = tester.getSize(cell);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    expect(
      tester.getSemantics(find.bySemanticsLabel(S.avatarLabel(2))),
      isSemantics(label: S.avatarLabel(2), isButton: true, isSelected: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(S.avatarLabel(0))),
      isSemantics(isSelected: false),
    );

    semantics.dispose();
  });

  testWidgets(
    'ensureMember signs in, then opens the profile when none exists',
    (tester) async {
      final controller = newController();
      await controller.start();
      final result = await openGate(tester, controller);

      await tester.tap(find.text('act'));
      await tester.pumpAndSettle();
      expect(find.text(S.joinTitle), findsOneWidget);
      expect(find.text(S.joinBody), findsOneWidget);

      await tester.tap(find.text(S.continueGoogle));
      await tester.pumpAndSettle();
      expect(auth.signIns, [SignInProvider.google]);
      expect(find.text(S.profileTitle), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Grace');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, S.join));
      await tester.pumpAndSettle();

      expect(api.callsOf('setProfile').single.args, {
        'name': 'Grace',
        'avatar': 0,
      });
      expect(result.value, isTrue);
    },
  );

  testWidgets('ensureMember on Android offers only Google', (tester) async {
    final controller = newController();
    await controller.start();
    await openGate(tester, controller);

    await tester.tap(find.text('act'));
    await tester.pumpAndSettle();

    expect(find.text(S.continueGoogle), findsOneWidget);
    expect(find.text(S.continueApple), findsNothing);
  });

  testWidgets('cancelled sign-in returns false without a SnackBar', (
    tester,
  ) async {
    auth.signedIn = false;
    final controller = newController();
    await controller.start();
    final result = await openGate(tester, controller);

    await tester.tap(find.text('act'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.continueGoogle));
    await tester.pumpAndSettle();

    expect(result.value, isFalse);
    expect(find.text(S.signInFailed), findsNothing);
  });

  testWidgets('a failed sign-in shows the SnackBar', (tester) async {
    auth.signInFailure = const CommunityException(CommunityFailure.unavailable);
    final controller = newController();
    await controller.start();
    final result = await openGate(tester, controller);

    await tester.tap(find.text('act'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.continueGoogle));
    await tester.pumpAndSettle();

    expect(result.value, isFalse);
    expect(find.text(S.signInFailed), findsOneWidget);
  });

  testWidgets('the sign-in sheet fits 320 dp at 2.0x text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final controller = newController();
    await controller.start();
    await openGate(tester, controller);
    await tester.tap(find.text('act'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(S.joinTitle), findsOneWidget);
    expect(find.widgetWithText(FilledButton, S.continueGoogle), findsOneWidget);
  });

  testWidgets('320 dp at 2.0x text has no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final controller = await joining();
    await openProfile(tester, controller);
    await tester.enterText(find.byType(TextField), 'Grace');
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text(S.profileTitle), findsOneWidget);
    expect(find.text(S.picture), findsOneWidget);
  });
}
