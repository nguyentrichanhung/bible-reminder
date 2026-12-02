import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/screens/hidden_people_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:bible_reminder/ui/widgets/share_pill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_community.dart';

HiddenPerson person(String id, String name, int avatar) =>
    HiddenPerson(id: id, name: name, avatar: avatar);

Profile reader(String id) => Profile(
  id: id,
  name: 'Reader',
  avatar: 0,
  isAdmin: false,
  nameLocked: false,
  nameChangedAt: null,
);

void main() {
  late FakeCommunityApi api;
  late FakeCommunityAuth auth;

  setUp(() {
    api = FakeCommunityApi();
    auth = FakeCommunityAuth();
  });

  /// Pushes the screen from a host page, the way Settings opens it, so a
  /// revoked session can be seen going back.
  Future<CommunityController> show(
    WidgetTester tester, {
    CommunityController? community,
    bool settle = true,
  }) async {
    final controller = community ?? CommunityController(api: api, auth: auth);
    if (community == null) addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: editorialTheme,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => HiddenPeopleScreen(community: controller),
                  ),
                ),
                child: const Text('open hidden people'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open hidden people'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
    return controller;
  }

  testWidgets('hidden people lists and unhides', (tester) async {
    api.hidden = [person('u1', 'Grace', 2), person('u2', 'Ada', 4)];
    await show(tester);

    expect(find.text('Grace'), findsOneWidget);
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text(S.unhide), findsNWidgets(2));
    for (final pill in find.byType(SharePill).evaluate()) {
      expect(
        tester.getSize(find.byWidget(pill.widget)).height,
        greaterThanOrEqualTo(48),
      );
    }

    await tester.tap(find.text(S.unhide).first);
    await tester.pumpAndSettle();

    expect(api.callsOf('unhidePerson').single.args['userId'], 'u1');
    expect(find.text('Grace'), findsNothing);
    expect(find.text('Ada'), findsOneWidget);
    // The feed reloads so the unhidden person's posts come back.
    expect(api.count('feed'), 1);
  });

  testWidgets('a second Unhide on the same row does nothing', (tester) async {
    api.hidden = [person('u1', 'Grace', 2)];
    final hold = api.holdNext('unhidePerson');
    await show(tester);

    await tester.tap(find.text(S.unhide));
    await tester.pump();

    // The pill disables itself while its call runs.
    expect(tester.widget<SharePill>(find.byType(SharePill)).onTap, isNull);
    await tester.tap(find.text(S.unhide), warnIfMissed: false);
    await tester.pump();

    expect(api.count('unhidePerson'), 1);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('Grace'), findsNothing);
  });

  testWidgets('a repeated Unhide does not remove a row that fails', (
    tester,
  ) async {
    api.hidden = [person('u1', 'Grace', 2)];
    final hold = api.holdNext('unhidePerson');
    api.failNext(
      'unhidePerson',
      const CommunityException(CommunityFailure.unavailable),
    );
    await show(tester);

    await tester.tap(find.text(S.unhide));
    await tester.pump();
    await tester.tap(find.text(S.unhide), warnIfMissed: false);
    await tester.pump();
    expect(api.count('unhidePerson'), 1);

    hold.complete();
    await tester.pumpAndSettle();

    expect(find.text('Grace'), findsOneWidget);
    expect(find.text(S.cantReach), findsOneWidget);
  });

  testWidgets('a revoked session on the list clears the account', (
    tester,
  ) async {
    auth.userId = 'me';
    api.failures['hiddenPeople'] = const CommunityException(
      CommunityFailure.signedOut,
    );
    final controller = await show(tester);

    expect(find.byType(HiddenPeopleScreen), findsNothing);
    expect(find.text(S.cantReach), findsNothing);
    expect(controller.state, CommunityState.signedOut);
    expect(auth.signOuts, 1);
  });

  testWidgets('another account closes the list', (tester) async {
    auth.userId = 'me';
    api.profile = reader('me');
    api.hidden = [person('u1', 'Grace', 2)];
    final controller = await show(tester);
    await controller.start();
    expect(find.text('Grace'), findsOneWidget);

    // The list belongs to the account that opened it (R26a).
    api.profile = reader('other');
    api.hidden = [person('u2', 'Ada', 4)];
    auth.signedInAs('other');
    await tester.pumpAndSettle();

    expect(controller.profile?.id, 'other');
    expect(find.byType(HiddenPeopleScreen), findsNothing);
    expect(find.text('Ada'), findsNothing);
    expect(find.text('open hidden people'), findsOneWidget);
  });

  testWidgets('another account during the first load closes the list', (
    tester,
  ) async {
    auth.userId = 'me';
    api.profile = reader('me');
    api.hidden = [person('u1', 'Grace', 2)];
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);
    await controller.start();
    final first = api.holdNext('hiddenPeople');
    await show(tester, community: controller, settle: false);

    // The identity changes before the list that was asked for arrives.
    api.profile = reader('other');
    auth.signedInAs('other');
    await tester.pump();
    first.complete();
    await tester.pumpAndSettle();

    expect(controller.profile?.id, 'other');
    expect(find.byType(HiddenPeopleScreen), findsNothing);
    expect(find.text('Grace'), findsNothing);
  });

  testWidgets('a revoked session on Unhide clears the account', (tester) async {
    api.hidden = [person('u1', 'Grace', 2)];
    auth.userId = 'me';
    api.failures['unhidePerson'] = const CommunityException(
      CommunityFailure.signedOut,
    );
    final controller = await show(tester);

    await tester.tap(find.text(S.unhide));
    await tester.pumpAndSettle();

    expect(find.byType(HiddenPeopleScreen), findsNothing);
    expect(find.text(S.cantReach), findsNothing);
    expect(controller.state, CommunityState.signedOut);
    expect(auth.signOuts, 1);
  });

  testWidgets('two revoked Unhides go back only once', (tester) async {
    api.hidden = [person('u1', 'Grace', 2), person('u2', 'Ada', 4)];
    auth.userId = 'me';
    api.failures['unhidePerson'] = const CommunityException(
      CommunityFailure.signedOut,
    );
    final first = api.holdNext('unhidePerson');
    final second = api.holdNext('unhidePerson');
    final controller = await show(tester);

    await tester.tap(find.text(S.unhide).first);
    await tester.pump();
    await tester.tap(find.text(S.unhide).last);
    await tester.pump();

    first.complete();
    second.complete();
    await tester.pumpAndSettle();

    expect(controller.state, CommunityState.signedOut);
    expect(find.byType(HiddenPeopleScreen), findsNothing);
    expect(find.text('open hidden people'), findsOneWidget);
  });

  testWidgets('a failed Unhide keeps the row', (tester) async {
    api.hidden = [person('u1', 'Grace', 2)];
    api.failNext(
      'unhidePerson',
      const CommunityException(CommunityFailure.unavailable),
    );
    await show(tester);

    await tester.tap(find.text(S.unhide));
    await tester.pumpAndSettle();

    expect(find.text(S.cantReach), findsOneWidget);
    expect(find.text('Grace'), findsOneWidget);
  });

  testWidgets('empty hidden list shows No one is hidden', (tester) async {
    await show(tester);

    expect(find.text(S.noHiddenPeople), findsOneWidget);
    expect(find.text(S.unhide), findsNothing);
  });

  testWidgets('a slow list shows a spinner', (tester) async {
    api.hidden = [person('u1', 'Grace', 2)];
    api.holdNext('hiddenPeople');
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: editorialTheme,
        home: HiddenPeopleScreen(community: controller),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Grace'), findsNothing);
  });

  testWidgets('an unreadable list says Cant reach', (tester) async {
    api.failures['hiddenPeople'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    await show(tester);

    expect(find.text(S.cantReach), findsOneWidget);
    expect(find.text(S.noHiddenPeople), findsNothing);
  });
}
