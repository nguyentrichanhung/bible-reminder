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

void main() {
  late FakeCommunityApi api;
  late FakeCommunityAuth auth;

  setUp(() {
    api = FakeCommunityApi();
    auth = FakeCommunityAuth();
  });

  Future<CommunityController> show(WidgetTester tester) async {
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: editorialTheme,
        home: HiddenPeopleScreen(community: controller),
      ),
    );
    await tester.pumpAndSettle();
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
    await tester.tap(find.text(S.unhide));
    await tester.pump();

    expect(api.count('unhidePerson'), 1);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('Grace'), findsNothing);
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
