import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/community/community_config.dart';
import 'package:bible_reminder/community/community_open.dart';
import 'package:bible_reminder/community/session_flag.dart';
import 'package:bible_reminder/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fakes/fake_community.dart';

const _unset = CommunityConfig(
  url: '',
  anonKey: '',
  googleWebClientId: '',
  googleIosClientId: '',
);

const _configured = CommunityConfig(
  url: 'https://example.supabase.co',
  anonKey: 'anon-key',
  googleWebClientId: 'web-client',
  googleIosClientId: '',
);

Profile reader({String id = 'me', String name = 'Grace'}) => Profile(
  id: id,
  name: name,
  avatar: 2,
  isAdmin: false,
  nameLocked: false,
  nameChangedAt: null,
);

FeedPost post(String id) => FeedPost(
  id: id,
  authorId: 'u1',
  authorName: 'Reader u1',
  authorAvatar: 0,
  code: 'set:peace',
  createdAt: DateTime.utc(2026, 12, 2, 12),
  counts: {Reaction.amen: 0, Reaction.wellDone: 0, Reaction.keepGoing: 0},
  mine: null,
  isMine: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<bool?> stored() async =>
      (await SharedPreferences.getInstance()).getBool('community.signedIn');

  late FakeCommunityApi api;
  late FakeCommunityAuth auth;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = FakeCommunityApi();
    auth = FakeCommunityAuth();
    api.feedPosts = [post('p1')];
  });

  CommunityController lazy(SessionFlag session) {
    final controller = CommunityController.lazy(
      () async => (api, auth),
      session: session,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  // These two run before anything initializes the SDK in this process.
  test('a launch without settings opens nothing', () async {
    final community = communityFor(_unset, await SessionFlag.read());

    expect(community.state, CommunityState.unconfigured);
    expect(community.hasSession, isFalse);
    expect(() => Supabase.instance, throwsA(isA<AssertionError>()));
  });

  test(
    'a launch with a stored session opens no SDK before an entry point',
    () async {
      SharedPreferences.setMockInitialValues({'community.signedIn': true});
      final community = communityFor(_configured, await SessionFlag.read());

      // Settings can answer, and Community is still unstarted: no SDK, no call.
      expect(community.hasSession, isTrue);
      expect(community.state, CommunityState.loading);
      expect(() => Supabase.instance, throwsA(isA<AssertionError>()));
      expect(api.calls, isEmpty);
    },
  );

  test(
    'a cold start with a session reads the feed and the account once',
    () async {
      SharedPreferences.setMockInitialValues({'community.signedIn': true});
      api.profile = reader();
      auth.userId = 'me';
      final hold = api.holdNext('myProfile');
      final controller = lazy(await SessionFlag.read());

      final loading = controller.start();
      await pumpEventQueue();
      // The session the SDK reports is the one this start already loads.
      auth.emitUserIdChange('me');
      await pumpEventQueue();
      hold.complete();
      await loading;

      expect(api.count('feed'), 1);
      expect(api.count('myProfile'), 1);
      expect(controller.state, CommunityState.member);
      expect(controller.hasSession, isTrue);
    },
  );

  test('a flag that outlived its session ends signed out', () async {
    SharedPreferences.setMockInitialValues({'community.signedIn': true});
    final controller = lazy(await SessionFlag.read());

    await controller.start();
    await pumpEventQueue();

    expect(controller.state, CommunityState.signedOut);
    expect(controller.hasSession, isFalse);
    expect(await stored(), isNull);
  });

  test('a session the flag does not know about becomes the flag', () async {
    api.profile = reader();
    auth.userId = 'me';
    final controller = lazy(await SessionFlag.read());
    expect(controller.hasSession, isFalse);

    await controller.start();
    await pumpEventQueue();

    expect(controller.hasSession, isTrue);
    expect(await stored(), isTrue);
  });

  test('a sign-out clears the flag for the next launch', () async {
    SharedPreferences.setMockInitialValues({'community.signedIn': true});
    api.profile = reader();
    auth.userId = 'me';
    final controller = lazy(await SessionFlag.read());

    await controller.start();
    await controller.signOut();
    await pumpEventQueue();

    expect(controller.hasSession, isFalse);
    expect(await stored(), isNull);
  });

  test('openCommunity opens the SDK and a later call reuses it', () async {
    final (first, auth1) = await openCommunity(
      _configured,
      TargetPlatform.android,
    );
    expect(first, isA<CommunityApi>());
    expect(auth1.userId, isNull);
    expect(Supabase.instance.client.auth.currentUser, isNull);

    final (second, _) = await openCommunity(
      _configured,
      TargetPlatform.android,
    );
    expect(second, isNotNull);
  });
}
