import 'dart:async';

import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_auth.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/community/session_flag.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_community.dart';

FeedPost post(
  String id, {
  String author = 'u1',
  Reaction? mine,
  int amen = 0,
}) => FeedPost(
  id: id,
  authorId: author,
  authorName: 'Reader $author',
  authorAvatar: 0,
  code: 'set:peace',
  createdAt: DateTime.utc(2026, 12, 2, 12),
  counts: {Reaction.amen: amen, Reaction.wellDone: 0, Reaction.keepGoing: 0},
  mine: mine,
  isMine: author == 'me',
);

Profile reader({String id = 'me', String name = 'Grace'}) => Profile(
  id: id,
  name: name,
  avatar: 2,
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

  Future<CommunityController> started() async {
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);
    await controller.start();
    return controller;
  }

  test('signed out still reads the feed', () async {
    api.feedPosts = [post('p1'), post('p2')];

    final controller = await started();

    expect(controller.state, CommunityState.signedOut);
    expect(controller.posts.map((p) => p.id), ['p1', 'p2']);
    expect(controller.postedCodes, isEmpty);
    expect(api.count('myProfile'), 0);
  });

  test('start loads once and refresh reloads', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();

    await controller.start();

    expect(api.count('feed'), 1);
    expect(controller.posts.map((p) => p.id), ['p1']);

    await controller.refresh();

    expect(api.count('feed'), 2);
  });

  test('a second start joins the page the first one is loading', () async {
    api.feedPosts = [post('p1')];
    final hold = api.holdNext('feed');
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);

    final first = controller.start();
    final second = controller.start();
    expect(identical(first, second), isTrue);
    await pumpEventQueue();
    expect(api.count('feed'), 1);

    hold.complete();
    await Future.wait([first, second]);

    expect(api.count('feed'), 1);
    expect(controller.posts.map((p) => p.id), ['p1']);
  });

  test(
    'an unknown account failure during start leaves the state settled',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      api.failNext(
        'myProfile',
        const CommunityException(CommunityFailure.unknown),
      );
      final controller = CommunityController(api: api, auth: auth);
      addTearDown(controller.dispose);

      await controller.start();

      expect(controller.state, CommunityState.unavailable);

      // The memoized first page is done, so a second start neither refetches
      // nor throws, and a refresh recovers.
      await controller.start();
      expect(api.count('feed'), 1);

      await controller.refresh();

      expect(controller.state, CommunityState.member);
    },
  );

  test(
    'an unexpected first-page error leaves the controller unavailable',
    () async {
      api.feedPosts = [post('p1')];
      api.failNext('feed', const FormatException('bad page'));
      final controller = CommunityController(api: api, auth: auth);
      addTearDown(controller.dispose);

      await controller.start();

      expect(controller.state, CommunityState.unavailable);

      await controller.refresh();

      expect(controller.state, CommunityState.signedOut);
      expect(controller.posts.map((p) => p.id), ['p1']);
    },
  );

  test('unavailable server shows unavailable and refresh recovers', () async {
    api.failures['feed'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    api.feedPosts = [post('p1')];
    final controller = await started();

    expect(controller.state, CommunityState.unavailable);
    expect(controller.posts, isEmpty);

    api.failures.clear();
    await controller.refresh();

    expect(controller.state, CommunityState.signedOut);
    expect(controller.posts.map((p) => p.id), ['p1']);
  });

  test('first sign-in without a profile needs a profile, then member after saveProfile', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();
    expect(controller.state, CommunityState.signedOut);

    expect(await controller.signIn(SignInProvider.google), isTrue);
    expect(auth.signIns, [SignInProvider.google]);
    expect(controller.state, CommunityState.needsProfile);
    expect(controller.profile, isNull);
    expect(controller.postedCodes, isEmpty);

    await controller.saveProfile(name: 'Grace', avatar: 3);

    expect(controller.state, CommunityState.member);
    expect(controller.profile?.name, 'Grace');
    expect(controller.profile?.avatar, 3);
    expect(api.callsOf('setProfile').single.args, {
      'name': 'Grace',
      'avatar': 3,
    });
  });

  test('saveProfile surfaces nameTooSoon with retryAt', () async {
    final controller = await started();
    final retryAt = DateTime.utc(2026, 12, 20);
    api.failures['setProfile'] = CommunityException(
      CommunityFailure.nameTooSoon,
      retryAt: retryAt,
    );

    await expectLater(
      controller.saveProfile(name: 'Grace', avatar: 1),
      throwsA(
        isA<CommunityException>().having((e) => e.retryAt, 'retryAt', retryAt),
      ),
    );
    expect(controller.state, CommunityState.signedOut);

    // The in-flight guard is released after a failure.
    api.failures.clear();
    await controller.saveProfile(name: 'Grace', avatar: 1);
    expect(controller.state, CommunityState.member);
  });

  test('react is optimistic, toggles off, and rolls back on failure', () async {
    api.feedPosts = [post('p1', amen: 2)];
    final controller = await started();
    final hold = api.holdNext('react');

    final first = controller.react('p1', Reaction.amen);
    expect(controller.posts.single.counts[Reaction.amen], 3);
    expect(controller.posts.single.mine, Reaction.amen);
    hold.complete();
    await first;

    final second = controller.react('p1', Reaction.amen);
    expect(controller.posts.single.counts[Reaction.amen], 2);
    expect(controller.posts.single.mine, isNull);
    await second;

    // Back to 3 with mine amen, the state the failed call must restore.
    await controller.react('p1', Reaction.amen);
    expect(controller.posts.single.counts[Reaction.amen], 3);

    final seen = <Reaction?>[];
    controller.addListener(() => seen.add(controller.posts.single.mine));
    api.failures['react'] = const CommunityException(
      CommunityFailure.unavailable,
    );

    final failing = controller.react('p1', Reaction.wellDone);
    expect(controller.posts.single.mine, Reaction.wellDone);
    expect(controller.posts.single.counts[Reaction.wellDone], 1);
    await expectLater(failing, throwsA(isA<CommunityException>()));

    expect(seen, [Reaction.wellDone, Reaction.amen]);
    expect(controller.posts.single.counts[Reaction.amen], 3);
    expect(controller.posts.single.counts[Reaction.wellDone], 0);
    expect(controller.posts.single.mine, Reaction.amen);
  });

  test('double react while in flight sends one call', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();
    final hold = api.holdNext('react');

    final first = controller.react('p1', Reaction.amen);
    final second = controller.react('p1', Reaction.amen);
    hold.complete();
    await Future.wait([first, second]);

    expect(api.count('react'), 1);
    expect(controller.posts.single.counts[Reaction.amen], 1);
  });

  test('double share while in flight sends one call', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    final hold = api.holdNext('createPost');

    final first = controller.share('set:peace');
    final second = controller.share('set:peace');
    hold.complete();
    await Future.wait([first, second]);

    expect(api.count('createPost'), 1);
    expect(controller.postedCodes, {'set:peace'});
  });

  test('double saveProfile while in flight sends one call', () async {
    final controller = await started();
    final hold = api.holdNext('setProfile');

    final first = controller.saveProfile(name: 'Grace', avatar: 1);
    final second = controller.saveProfile(name: 'Grace', avatar: 1);
    hold.complete();
    await Future.wait([first, second]);

    expect(api.count('setProfile'), 1);
    expect(controller.state, CommunityState.member);
  });

  test('hidePerson removes every loaded post by that author', () async {
    api.feedPosts = [
      post('p1', author: 'u2'),
      post('p2', author: 'u3'),
      post('p3', author: 'u2'),
    ];
    final controller = await started();

    await controller.hidePerson('u2');

    expect(controller.posts.map((p) => p.id), ['p2']);
    expect(api.callsOf('hidePerson').single.args, {'userId': 'u2'});
  });

  test(
    "loadMore pages with the last post's cursor and stops when a page is short",
    () async {
      api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
      final controller = await started();
      expect(controller.posts, hasLength(20));
      expect(controller.hasMore, isTrue);

      final hold = api.holdNext('feed');
      final more = controller.loadMore();
      expect(controller.loadingMore, isTrue);
      expect(controller.posts, hasLength(20));
      hold.complete();
      await more;

      expect(controller.posts, hasLength(40));
      expect(controller.loadingMore, isFalse);
      final cursors = [
        for (final call in api.callsOf('feed')) call.args['before'],
      ];
      expect(cursors.last, isA<FeedCursor>().having((c) => c.id, 'id', 'p20'));

      await controller.loadMore();
      expect(controller.posts, hasLength(45));
      expect(controller.hasMore, isFalse);

      await controller.loadMore();
      expect(api.count('feed'), 3);
    },
  );

  test(
    'share adds to postedCodes; alreadyPosted is treated as shared',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      api.postCodes = {'set:peace'};
      final controller = await started();
      expect(controller.state, CommunityState.member);
      expect(controller.postedCodes, {'set:peace'});

      await controller.share('set:light');

      expect(controller.postedCodes, {'set:peace', 'set:light'});
      expect(api.callsOf('createPost').single.args, {'code': 'set:light'});

      api.failures['createPost'] = const CommunityException(
        CommunityFailure.alreadyPosted,
      );
      await controller.share('hours:100');

      expect(controller.postedCodes, contains('hours:100'));
      expect(controller.state, CommunityState.member);
    },
  );

  test(
    'a signedOut failure anywhere drops to signedOut and keeps the feed',
    () async {
      api.feedPosts = [post('p1'), post('p2')];
      auth.userId = 'me';
      api.profile = reader();
      api.postCodes = {'set:peace'};
      final controller = await started();
      expect(controller.state, CommunityState.member);

      // A failing sign-out must not stop the local session from ending.
      auth.signOutFailure = const CommunityException(
        CommunityFailure.unavailable,
      );
      api.failures['react'] = const CommunityException(
        CommunityFailure.signedOut,
      );

      await expectLater(
        controller.react('p1', Reaction.amen),
        throwsA(
          isA<CommunityException>().having(
            (e) => e.failure,
            'failure',
            CommunityFailure.signedOut,
          ),
        ),
      );

      expect(controller.state, CommunityState.signedOut);
      expect(controller.profile, isNull);
      expect(controller.postedCodes, isEmpty);
      expect(controller.posts.map((p) => p.id), ['p1', 'p2']);
      expect(auth.signOuts, 1);
    },
  );

  test('an auth stream error neither throws nor ends the session', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    expect(controller.state, CommunityState.member);

    auth.emitError(StateError('refresh failed'));
    await pumpEventQueue();

    expect(controller.state, CommunityState.member);
    expect(controller.profile?.name, 'Grace');
    expect(auth.signOuts, 0);
  });

  test(
    'two retries after a start that could not open share one attempt',
    () async {
      var opens = 0;
      final controller = CommunityController.lazy(() async {
        opens++;
        if (opens == 1) throw StateError('offline');
        return (api, auth);
      }, session: SessionFlag(value: false));
      addTearDown(controller.dispose);

      await controller.start();
      expect(controller.state, CommunityState.unavailable);

      final hold = api.holdNext('feed');
      final first = controller.retryStart();
      final second = controller.retryStart();
      expect(identical(first, second), isTrue);
      hold.complete();
      await Future.wait([first, second]);

      // One SDK open and one page: the second tap joins the retry (R30a).
      expect(opens, 2);
      expect(api.count('feed'), 1);
      expect(controller.state, CommunityState.signedOut);
    },
  );

  test('a guest start that hears null is not a lost session', () async {
    api.feedPosts = [post('p1')];
    api.failures['feed'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    final hold = api.holdNext('feed');
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);

    final loading = controller.start();
    await pumpEventQueue();
    expect(api.count('feed'), 1);

    // The SDK's first session event for a guest is a null (R24a).
    auth.emitUserIdChange(null);
    await pumpEventQueue();
    expect(controller.state, CommunityState.loading);

    hold.complete();
    await loading;

    expect(api.count('feed'), 1);
    expect(controller.state, CommunityState.unavailable);
    expect(controller.generation, 0);
  });

  test('a sign-out empties the feed before the reload lands', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    expect(controller.posts, hasLength(1));

    final hold = auth.holdSignOut = Completer<void>();
    final signingOut = controller.signOut();

    // The session is over at once: nothing it loaded stays on screen (R26a).
    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
    expect(controller.posts, isEmpty);

    hold.complete();
    await signingOut;
  });

  test(
    'an account change during a reload still loads the newest account',
    () async {
      api.feedPosts = [post('a1', author: 'me')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();

      // B's first page is on its way when C signs in.
      api.feedPosts = [post('b1')];
      final holdB = api.holdNext('feed');
      api.profile = reader(id: 'b', name: 'Bob');
      auth.signedInAs('b');
      await pumpEventQueue();
      expect(api.count('feed'), 2);

      api.feedPosts = [post('c1')];
      api.profile = reader(id: 'c', name: 'Cara');
      auth.signedInAs('c');
      await pumpEventQueue();
      expect(controller.profile?.name, 'Cara');
      expect(controller.posts.map((p) => p.id), ['c1']);

      // B's page arrives carrying B's rows, and never lands (R26a).
      api.feedPosts = [post('b1')];
      holdB.complete();
      await pumpEventQueue();
      expect(controller.posts.map((p) => p.id), ['c1']);
      expect(api.count('feed'), 3);
    },
  );

  test('a sign-out drops the feed and pages it again from the top', () async {
    api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    await controller.loadMore();
    expect(controller.posts, hasLength(40));
    expect(api.callsOf('feed').last.args['before'], isNotNull);

    api.feedPosts = [for (var i = 1; i <= 30; i++) post('v$i')];
    auth.signedInAs(null);
    await pumpEventQueue();

    expect(controller.state, CommunityState.signedOut);
    expect(controller.posts.first.id, 'v1');
    expect(api.callsOf('feed').last.args['before'], isNull);
    await controller.loadMore();
    expect(controller.posts.last.id, 'v30');
  });

  test(
    'another account replaces the feed and every per-account cache',
    () async {
      api.feedPosts = [post('p1', author: 'me', mine: Reaction.amen)];
      auth.userId = 'me';
      api.profile = reader();
      api.postCodes = {'set:peace'};
      final controller = await started();
      expect(controller.posts.single.mine, Reaction.amen);

      // The next account sees the same post without the first one's reaction.
      api.feedPosts = [post('p1')];
      api.profile = reader(id: 'other', name: 'Ruth');
      api.postCodes = {'hours:100'};
      auth.signedInAs('other');
      await pumpEventQueue();

      expect(controller.profile?.name, 'Ruth');
      expect(controller.postedCodes, {'hours:100'});
      expect(controller.posts.single.mine, isNull);
      expect(controller.posts.single.isMine, isFalse);
    },
  );

  test(
    'a page in flight during a sign-in does not land in the new feed',
    () async {
      api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
      final controller = await started();
      final hold = api.holdNext('feed');
      final more = controller.loadMore();
      await pumpEventQueue();

      api.feedPosts = [post('b1')];
      api.profile = reader();
      auth.signedInAs('me');
      await pumpEventQueue();
      hold.complete();
      await more;

      expect(controller.posts.map((p) => p.id), ['b1']);
    },
  );

  test('a session change loads the profile, and losing it clears it', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();
    expect(controller.state, CommunityState.signedOut);

    api.profile = reader();
    api.postCodes = {'set:peace'};
    auth.signedInAs('me');
    await pumpEventQueue();

    expect(controller.state, CommunityState.member);
    expect(controller.profile?.name, 'Grace');
    expect(controller.postedCodes, {'set:peace'});

    auth.signedInAs(null);
    await pumpEventQueue();

    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
    expect(controller.postedCodes, isEmpty);
    expect(auth.signOuts, 0);
  });

  test('deleteAccount calls the API once then signs out', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    expect(controller.state, CommunityState.member);
    final hold = api.holdNext('deleteAccount');

    final first = controller.deleteAccount();
    final second = controller.deleteAccount();
    hold.complete();
    await Future.wait([first, second]);

    expect(api.count('deleteAccount'), 1);
    expect(auth.signOuts, 1);
    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
    expect(controller.posts, hasLength(1));
  });

  test(
    'a profile save that lands after a sign-out publishes nothing',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      final hold = api.holdNext('setProfile');

      final saving = controller.saveProfile(name: 'New', avatar: 3);
      await pumpEventQueue();
      auth.signedInAs(null);
      await pumpEventQueue();
      hold.complete();
      await saving;

      expect(controller.state, CommunityState.signedOut);
      expect(controller.profile, isNull);
    },
  );

  test(
    'a profile save cannot publish into the account that replaced it',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      final hold = api.holdNext('setProfile');

      final saving = controller.saveProfile(name: 'New', avatar: 3);
      await pumpEventQueue();
      api.profile = reader(id: 'other', name: 'Ruth');
      auth.signedInAs('other');
      await pumpEventQueue();
      hold.complete();
      await saving;

      expect(controller.state, CommunityState.member);
      expect(controller.profile?.name, 'Ruth');
    },
  );

  test(
    'a share that lands after an account change is not marked Shared',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      final hold = api.holdNext('createPost');

      final sharing = controller.share('set:light');
      await pumpEventQueue();
      api.profile = reader(id: 'other', name: 'Ruth');
      auth.signedInAs('other');
      await pumpEventQueue();
      hold.complete();
      await sharing;

      expect(controller.postedCodes, isNot(contains('set:light')));
    },
  );

  test('a new account is not a member until its own profile loads', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    expect(controller.state, CommunityState.member);
    final hold = api.holdNext('myProfile');

    api.profile = reader(id: 'b', name: 'Bob');
    auth.signedInAs('b');
    await pumpEventQueue();
    expect(controller.state, CommunityState.loading);
    expect(controller.profile, isNull);

    hold.complete();
    await pumpEventQueue();
    expect(controller.state, CommunityState.member);
    expect(controller.profile?.name, 'Bob');
  });

  test('a stale account load does not reload the newer feed', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    final bLoad = api.holdNext('myProfile');
    api.profile = reader(id: 'b', name: 'Bob');
    auth.signedInAs('b');
    await pumpEventQueue();

    api.profile = reader(id: 'c', name: 'Cy');
    auth.signedInAs('c');
    await pumpEventQueue();
    expect(controller.profile?.name, 'Cy');
    final feeds = api.count('feed');

    // B's load lands after C's: it must not start another page for C.
    api.failures['feed'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    bLoad.complete();
    await pumpEventQueue();
    expect(api.count('feed'), feeds);
    expect(controller.state, CommunityState.member);
  });

  test('a held share or reaction does not block the next account', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    final shareHold = api.holdNext('createPost');
    final reactHold = api.holdNext('react');
    final sharing = controller.share('set:light');
    final reacting = controller.react('p1', Reaction.amen);
    await pumpEventQueue();

    api.profile = reader(id: 'other', name: 'Ruth');
    auth.signedInAs('other');
    await pumpEventQueue();

    // The new account's own taps go out while the old ones are still held.
    await controller.share('set:light');
    await controller.react('p1', Reaction.amen);
    expect(api.count('createPost'), 2);
    expect(api.count('react'), 2);
    expect(controller.postedCodes, contains('set:light'));

    shareHold.complete();
    reactHold.complete();
    await sharing;
    await reacting;
  });

  test(
    'a deletion that lands after an account change leaves it signed in',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      final hold = api.holdNext('deleteAccount');

      final deleting = controller.deleteAccount();
      await pumpEventQueue();
      api.profile = reader(id: 'other', name: 'Ruth');
      auth.signedInAs('other');
      await pumpEventQueue();
      hold.complete();
      await deleting;

      expect(controller.state, CommunityState.member);
      expect(auth.signOuts, 0);
    },
  );

  test('a react that fails after an account change leaves the new feed', () async {
    api.feedPosts = [post('p1', amen: 5)];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    final hold = api.holdNext('react');

    final reacting = controller.react('p1', Reaction.amen);
    await pumpEventQueue();
    api.feedPosts = [post('p1', amen: 9)];
    api.profile = reader(id: 'other', name: 'Ruth');
    auth.signedInAs('other');
    await pumpEventQueue();
    api.failures['react'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    hold.complete();
    await expectLater(reacting, throwsA(isA<CommunityException>()));

    // The old account's counts are not put back over the feed (they become the
    // replaced account's own numbers once R26 reloads it).
    expect(controller.posts.single.counts[Reaction.amen], greaterThan(5));
  });

  test('a late profile load cannot revive a signed-out session', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    api.postCodes = {'set:peace'};
    final hold = api.holdNext('myProfile');
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);

    final loading = controller.start();
    await pumpEventQueue();
    expect(api.count('myProfile'), 1);

    auth.signedInAs(null);
    await pumpEventQueue();
    hold.complete();
    await loading;

    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
    expect(controller.postedCodes, isEmpty);
    expect(controller.posts.map((p) => p.id), ['p1']);
  });

  test('reloadProfile cannot revive a local sign-out', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    expect(controller.state, CommunityState.member);
    final loads = api.count('myProfile');

    final hold = auth.holdSignOut = Completer<void>();
    final signingOut = controller.signOut();
    expect(controller.state, CommunityState.signedOut);
    // The auth side still holds the user while its sign-out waits.
    expect(auth.userId, 'me');

    expect(await controller.reloadProfile(), isFalse);
    hold.complete();
    await signingOut;

    expect(api.count('myProfile'), loads);
    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
  });

  test('a signedOut failure from signIn ends the session', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    expect(controller.state, CommunityState.member);
    auth.signInFailure = const CommunityException(CommunityFailure.signedOut);

    expect(await controller.signIn(SignInProvider.google), isFalse);

    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
    expect(auth.signOuts, 1);
  });

  test('a signedOut failure from signOut still ends the session', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    auth.signOutFailure = const CommunityException(CommunityFailure.signedOut);

    // The user's own sign-out is the one place the error surfaces.
    await expectLater(controller.signOut(), throwsA(isA<CommunityException>()));

    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
    expect(auth.signOuts, 1);
  });

  test('a page that arrives after a refresh is dropped', () async {
    api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
    final controller = await started();
    final hold = api.holdNext('feed');

    final more = controller.loadMore();
    await pumpEventQueue();
    api.feedPosts = [post('fresh')];
    await controller.refresh();
    hold.complete();
    await more;

    expect(controller.posts.map((p) => p.id), ['fresh']);
    expect(controller.hasMore, isFalse);
  });

  test('a guest whose feed is refused is not a lost session', () async {
    api.failures['feed'] = const CommunityException(CommunityFailure.signedOut);
    final controller = await started();
    await pumpEventQueue();

    // One sign-out clears whatever the SDK holds; no reload loop follows.
    expect(api.count('feed'), 1);
    expect(auth.signOuts, 1);
    expect(controller.state, CommunityState.signedOut);
  });

  test('a refused feed after a real loss reloads once', () async {
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    api.failures['feed'] = const CommunityException(CommunityFailure.signedOut);

    await controller.refresh();
    await pumpEventQueue();

    // The member's loss reloads once; the refused guest reload stops there.
    expect(auth.signOuts, 2);
    expect(api.count('feed'), 3);
    expect(controller.state, CommunityState.signedOut);
  });

  test('a refresh during a page leaves paging open', () async {
    api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
    final controller = await started();
    final stale = api.holdNext('feed');

    final more = controller.loadMore();
    await pumpEventQueue();
    await controller.refresh();
    stale.complete();
    await more;

    // The refreshed feed pages again; the dropped page took no latch with it.
    expect(controller.loadingMore, isFalse);
    await controller.loadMore();
    expect(api.count('feed'), 4);
    expect(controller.posts, hasLength(40));
  });

  test(
    'a page from the previous feed does not free the new feed latch',
    () async {
      api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();

      final stale = api.holdNext('feed');
      final paging = controller.loadMore();
      await pumpEventQueue();

      // Another account replaces the feed while the old page is still out.
      api.feedPosts = [for (var i = 1; i <= 45; i++) post('q$i')];
      api.profile = reader(id: 'b', name: 'Bob');
      auth.signedInAs('b');
      await pumpEventQueue();
      expect(controller.posts, hasLength(20));

      final held = api.holdNext('feed');
      final more = controller.loadMore();
      await pumpEventQueue();
      expect(controller.loadingMore, isTrue);

      // The old page lands: it must not reopen paging for the new feed.
      stale.complete();
      await paging;
      expect(controller.loadingMore, isTrue);

      await controller.loadMore();
      expect(api.count('feed'), 4);

      held.complete();
      await more;
      expect(controller.posts, hasLength(40));
    },
  );

  test(
    'a refresh that finishes after a page keeps the refreshed feed',
    () async {
      api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
      final controller = await started();
      final hold = api.holdNext('feed');

      final refreshing = controller.refresh();
      await pumpEventQueue();
      await controller.loadMore();
      hold.complete();
      await refreshing;

      expect(controller.posts.map((p) => p.id), [
        for (var i = 1; i <= 20; i++) 'p$i',
      ]);
      expect(controller.hasMore, isTrue);
    },
  );

  test('a request that finishes after dispose does not notify', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final hold = api.holdNext('feed');
    final controller = CommunityController(api: api, auth: auth);

    final loading = controller.start();
    await pumpEventQueue();
    controller.dispose();
    hold.complete();

    await loading;
    expect(api.count('feed'), 1);
  });

  test('a refused admin call forgets the cached admin role', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = const Profile(
      id: 'me',
      name: 'Grace',
      avatar: 2,
      isAdmin: true,
      nameLocked: false,
      nameChangedAt: null,
    );
    final controller = await started();
    expect(controller.profile?.isAdmin, isTrue);

    api.failures['adminSetHidden'] = const CommunityException(
      CommunityFailure.notAllowed,
    );
    await expectLater(
      controller.adminSetHidden('p1', true),
      throwsA(isA<CommunityException>()),
    );

    // Settings reads this flag to offer All posts.
    expect(controller.profile?.isAdmin, isFalse);
    expect(controller.state, CommunityState.member);
  });

  test('deleting my own post frees its code to share again', () async {
    api.feedPosts = [post('p1', author: 'me')];
    auth.userId = 'me';
    api.profile = reader();
    api.postCodes = {'set:peace'};
    final controller = await started();
    expect(controller.postedCodes, {'set:peace'});

    await controller.deletePost('p1');

    expect(controller.posts, isEmpty);
    expect(controller.postedCodes, isEmpty);
    await controller.share('set:peace');
    expect(api.callsOf('createPost').single.args, {'code': 'set:peace'});
  });

  test(
    'a failed hide does not bring back a post another hide removed',
    () async {
      api.feedPosts = [
        post('p1', author: 'u2'),
        post('p2', author: 'u2'),
        post('p3', author: 'u3'),
      ];
      final controller = await started();
      final hold = api.holdNext('hidePost');

      final hiding = controller.hidePost('p1');
      await pumpEventQueue();
      await controller.hidePerson('u2');
      expect(controller.posts.map((p) => p.id), ['p3']);

      api.failures['hidePost'] = const CommunityException(
        CommunityFailure.unavailable,
      );
      hold.complete();
      await expectLater(hiding, throwsA(isA<CommunityException>()));

      expect(controller.posts.map((p) => p.id), ['p3']);
      // A failed removal never reloads the feed.
      expect(api.count('feed'), 1);
    },
  );

  test('a failed hide puts back only its own rows', () async {
    api.feedPosts = [post('p1', author: 'u2'), post('p2', author: 'u3')];
    final controller = await started();
    api.failures['hidePost'] = const CommunityException(
      CommunityFailure.unavailable,
    );

    await expectLater(
      controller.hidePost('p1'),
      throwsA(isA<CommunityException>()),
    );

    expect(controller.posts.map((p) => p.id), ['p1', 'p2']);
    await controller.hidePerson('u2');
    expect(controller.posts.map((p) => p.id), ['p2']);
  });

  test(
    "a hide from the previous account leaves the new account's post alone",
    () async {
      api.feedPosts = [post('p1', author: 'u2')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      final holdA = api.holdNext('hidePost');

      // A's hide is on its way while B signs in and sees the same post.
      final hidingA = controller.hidePost('p1');
      await pumpEventQueue();
      api.profile = reader(id: 'other', name: 'Ruth');
      auth.signedInAs('other');
      await pumpEventQueue();
      expect(controller.posts.map((p) => p.id), ['p1']);

      holdA.complete();
      await hidingA;

      // A's removal is not B's: the post is still B's to see and hide (R27a).
      expect(controller.posts.map((p) => p.id), ['p1']);
    },
  );

  test(
    "a hide from the previous account does not release the new account's hold",
    () async {
      api.feedPosts = [post('p1', author: 'u2')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      final holdA = api.holdNext('hidePost');

      final hidingA = controller.hidePost('p1');
      await pumpEventQueue();
      api.profile = reader(id: 'other', name: 'Ruth');
      auth.signedInAs('other');
      await pumpEventQueue();

      // B hides the same post, then A's hide lands and B's own one fails.
      final holdB = api.holdNext('hidePost');
      final hidingB = controller.hidePost('p1');
      await pumpEventQueue();
      holdA.complete();
      await hidingA;
      api.failures['hidePost'] = const CommunityException(
        CommunityFailure.unavailable,
      );
      holdB.complete();
      await expectLater(hidingB, throwsA(isA<CommunityException>()));

      // A's late release must not hand B's failing hide a row nobody hid.
      expect(controller.posts.map((p) => p.id), ['p1']);
    },
  );

  test('a failed react restores its post and leaves a hide in place', () async {
    api.feedPosts = [post('p1', amen: 2), post('p2')];
    final controller = await started();
    final hold = api.holdNext('react');

    final reacting = controller.react('p1', Reaction.amen);
    await pumpEventQueue();
    await controller.hidePost('p2');
    expect(controller.posts.map((p) => p.id), ['p1']);

    api.failures['react'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    hold.complete();
    await expectLater(reacting, throwsA(isA<CommunityException>()));

    expect(controller.posts.map((p) => p.id), ['p1']);
    expect(controller.posts.single.counts[Reaction.amen], 2);
    expect(controller.posts.single.mine, isNull);
  });

  test('loadMore rethrows a failure and a later page still loads', () async {
    api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
    final controller = await started();
    final seen = <bool>[];
    controller.addListener(() => seen.add(controller.loadingMore));
    api.failures['feed'] = const CommunityException(
      CommunityFailure.unavailable,
    );

    await expectLater(
      controller.loadMore(),
      throwsA(isA<CommunityException>()),
    );

    expect(controller.loadingMore, isFalse);
    expect(seen, [true, false]);
    expect(controller.posts, hasLength(20));
    expect(controller.hasMore, isTrue);
    expect(controller.state, CommunityState.signedOut);

    api.failures.clear();
    await controller.loadMore();

    expect(controller.posts, hasLength(40));
  });

  test(
    'a page this build cannot show still pages on the server cursor',
    () async {
      api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
      final controller = await started();
      expect(controller.posts, hasLength(20));

      // A full page of codes this build drops: the server page, not the visible
      // rows, decides that more is coming and where it starts (R32).
      final next = FeedCursor(
        createdAt: DateTime.utc(2026, 12, 2, 12),
        id: 'p30',
      );
      api.pageOverride = FeedPage(posts: const [], rawCount: 20, cursor: next);
      await controller.loadMore();

      expect(controller.posts, hasLength(20));
      expect(controller.hasMore, isTrue);

      await controller.loadMore();

      expect(api.callsOf('feed').last.args['before'], next);
      expect(controller.posts, hasLength(35));
    },
  );

  test('paging keeps its cursor when a hide empties the feed', () async {
    api.feedPosts = [for (var i = 1; i <= 25; i++) post('p$i', author: 'u2')];
    final controller = await started();
    expect(controller.posts, hasLength(20));
    expect(controller.hasMore, isTrue);

    await controller.hidePerson('u2');
    expect(controller.posts, isEmpty);

    await controller.loadMore();

    expect(controller.posts.map((p) => p.id), [
      'p21',
      'p22',
      'p23',
      'p24',
      'p25',
    ]);
    expect(controller.hasMore, isFalse);
    expect(
      api.callsOf('feed').last.args['before'],
      isA<FeedCursor>().having((c) => c.id, 'id', 'p20'),
    );
  });

  test(
    'codes that land after a null user do not publish the profile',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      api.postCodes = {'set:peace'};
      final hold = api.holdNext('myPostCodes');
      final controller = CommunityController(api: api, auth: auth);
      addTearDown(controller.dispose);

      final loading = controller.start();
      await pumpEventQueue();
      expect(api.count('myPostCodes'), 1);

      auth.signedInAs(null);
      await pumpEventQueue();
      hold.complete();
      await loading;

      expect(controller.state, CommunityState.signedOut);
      expect(controller.profile, isNull);
      expect(controller.postedCodes, isEmpty);
    },
  );

  test('a stale load error leaves the new session alone', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final hold = api.holdNext('myProfile');
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);

    final loading = controller.start();
    await pumpEventQueue();
    expect(api.count('myProfile'), 1);

    // The session moves on and its own load lands; the first one then fails.
    api.profile = reader(id: 'other', name: 'Ruth');
    auth.signedInAs('other');
    await pumpEventQueue();
    expect(controller.profile?.name, 'Ruth');
    api.failures['myProfile'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    hold.complete();
    await loading;

    expect(controller.state, CommunityState.member);
    expect(controller.profile?.name, 'Ruth');
  });

  test(
    'a signedOut signIn failure signs out even when already signed out',
    () async {
      api.feedPosts = [post('p1')];
      final controller = await started();
      expect(controller.state, CommunityState.signedOut);
      auth.signInFailure = const CommunityException(CommunityFailure.signedOut);

      expect(await controller.signIn(SignInProvider.google), isFalse);

      expect(controller.state, CommunityState.signedOut);
      expect(auth.signOuts, 1);
    },
  );

  test('a sign-out that fails is retried by the next session loss', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    expect(controller.state, CommunityState.member);
    auth.signOutFailure = const CommunityException(
      CommunityFailure.unavailable,
    );

    await expectLater(controller.signOut(), throwsA(isA<CommunityException>()));
    expect(controller.state, CommunityState.signedOut);
    expect(auth.signOuts, 1);

    auth.signOutFailure = null;
    await controller.signOut();
    expect(auth.signOuts, 2);
  });

  test(
    'a null event sent during the sign-out makes one sign-out call',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      expect(controller.state, CommunityState.member);

      // The fake's signOut clears the user id and emits it, like Supabase does.
      await controller.signOut();
      await pumpEventQueue();

      expect(controller.state, CommunityState.signedOut);
      expect(auth.signOuts, 1);
    },
  );

  test(
    'a stale null event leaves the current session; a real one clears it',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      expect(controller.state, CommunityState.member);

      // The event belongs to an older session: auth still has this one.
      auth.emitUserIdChange(null);
      await pumpEventQueue();

      expect(controller.state, CommunityState.member);
      expect(controller.profile?.name, 'Grace');

      // Now the session really is gone.
      auth.userId = null;
      auth.emitUserIdChange(null);
      await pumpEventQueue();

      expect(controller.state, CommunityState.signedOut);
      expect(controller.profile, isNull);
      expect(controller.postedCodes, isEmpty);
      expect(auth.signOuts, 0);
    },
  );

  test(
    'a stale signedOut error leaves the new session and signs nothing out',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      final hold = api.holdNext('myProfile');
      final controller = CommunityController(api: api, auth: auth);
      addTearDown(controller.dispose);

      final loading = controller.start();
      await pumpEventQueue();
      expect(api.count('myProfile'), 1);

      // Re-signed in: a newer session replaced the one the call started for.
      auth.signedInAs('me2');
      await pumpEventQueue();
      expect(controller.state, CommunityState.member);

      api.failures['myProfile'] = const CommunityException(
        CommunityFailure.signedOut,
      );
      hold.complete();
      await loading;

      expect(controller.state, CommunityState.member);
      expect(controller.profile?.name, 'Grace');
      expect(auth.signOuts, 0);
    },
  );

  test(
    'signIn waits for a pending sign-out and keeps the new profile',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      expect(controller.state, CommunityState.member);

      final hold = auth.holdSignOut = Completer<void>();
      final signingOut = controller.signOut();
      await pumpEventQueue();
      expect(controller.state, CommunityState.signedOut);

      final signingIn = controller.signIn(SignInProvider.google);
      await pumpEventQueue();
      expect(auth.signIns, isEmpty);

      hold.complete();
      await signingOut;
      expect(await signingIn, isTrue);

      expect(controller.state, CommunityState.member);
      expect(controller.profile?.name, 'Grace');
    },
  );

  test('two sign-ins during a pending sign-out start one', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();

    final hold = auth.holdSignOut = Completer<void>();
    final signingOut = controller.signOut();
    await pumpEventQueue();
    final first = controller.signIn(SignInProvider.google);
    final second = controller.signIn(SignInProvider.google);

    hold.complete();
    await signingOut;
    expect(await second, isFalse);
    expect(await first, isTrue);
    expect(auth.signIns, hasLength(1));
  });

  test('an unavailable feed does not page', () async {
    api.feedPosts = [for (var i = 0; i < 25; i++) post('p$i')];
    final controller = await started();
    expect(controller.hasMore, isTrue);
    api.failures['feed'] = const CommunityException(
      CommunityFailure.unavailable,
    );
    await controller.refresh();
    expect(controller.state, CommunityState.unavailable);
    final before = api.count('feed');

    await controller.loadMore();

    expect(api.count('feed'), before);
    expect(controller.loadingMore, isFalse);
  });

  test(
    'a failed sign-out is retried by the next loss, not by a null event',
    () async {
      api.feedPosts = [post('p1')];
      auth.userId = 'me';
      api.profile = reader();
      final controller = await started();
      expect(controller.state, CommunityState.member);
      auth.signOutFailure = const CommunityException(
        CommunityFailure.unavailable,
      );

      await expectLater(
        controller.signOut(),
        throwsA(isA<CommunityException>()),
      );
      expect(auth.signOuts, 1);

      auth.signOutFailure = null;
      auth.userId = null;
      auth.emitUserIdChange(null);
      await pumpEventQueue();
      expect(auth.signOuts, 1);

      api.failures['createPost'] = const CommunityException(
        CommunityFailure.signedOut,
      );
      await expectLater(
        controller.share('set:peace'),
        throwsA(isA<CommunityException>()),
      );

      expect(auth.signOuts, 2);
    },
  );

  test(
    'a first-page failure for the new identity stands after an auth change',
    () async {
      api.feedPosts = [post('p1')];
      final hold = api.holdNext('feed');
      final controller = CommunityController(api: api, auth: auth);
      addTearDown(controller.dispose);

      final loading = controller.start();
      await pumpEventQueue();
      api.failures['feed'] = const CommunityException(
        CommunityFailure.unavailable,
      );
      auth.signedInAs('me');
      await pumpEventQueue();
      hold.complete();
      await loading;

      expect(controller.state, CommunityState.unavailable);
      expect(controller.posts, isEmpty);
    },
  );

  test('a user sign-out that throws ends signed out and rethrows', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    auth.signOutFailure = const CommunityException(
      CommunityFailure.unavailable,
    );

    await expectLater(controller.signOut(), throwsA(isA<CommunityException>()));

    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
    expect(controller.postedCodes, isEmpty);
  });

  test('a signIn whose account load is superseded returns false', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();
    expect(controller.state, CommunityState.signedOut);
    api.profile = reader();
    final hold = api.holdNext('myProfile');

    final signingIn = controller.signIn(SignInProvider.google);
    await pumpEventQueue();
    expect(api.count('myProfile'), 1);

    // The session is lost while the profile for it is still loading.
    auth.signedInAs(null);
    await pumpEventQueue();
    hold.complete();

    expect(await signingIn, isFalse);
    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
  });

  test('a signedOut from the new account load runs the loss path', () async {
    api.feedPosts = [post('p1')];
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);
    final feedHold = api.holdNext('feed');

    final loading = controller.start();
    await pumpEventQueue();

    // Another account becomes current while the first page is in flight, and
    // its own account load reports the session gone. The held page is stale
    // and must not land in the new identity's feed.
    api.profile = reader();
    api.failNext(
      'myProfile',
      const CommunityException(CommunityFailure.signedOut),
    );
    auth.signedInAs('b');
    await pumpEventQueue();
    feedHold.complete();
    await loading;

    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
    expect(auth.signOuts, 1);
  });

  test(
    'a stale signedOut feed error leaves the newer load in charge',
    () async {
      api.feedPosts = [post('p1')];
      final controller = CommunityController(api: api, auth: auth);
      addTearDown(controller.dispose);
      final feedHold = api.holdNext('feed');
      final profileHold = api.holdNext('myProfile');

      final loading = controller.start();
      await pumpEventQueue();

      // An account change starts its own load, which is still in flight.
      api.profile = reader();
      auth.signedInAs('b');
      await pumpEventQueue();
      expect(controller.state, CommunityState.loading);

      api.failNext(
        'feed',
        const CommunityException(CommunityFailure.signedOut),
      );
      feedHold.complete();
      await loading;

      // The superseded page reports nothing; the account change's own load
      // settles the state, so the tab never stays on the spinner.
      expect(controller.state, CommunityState.loading);
      expect(auth.signOuts, 0);

      profileHold.complete();
      await pumpEventQueue();
      expect(controller.state, CommunityState.member);
    },
  );

  test('another account signing in during signIn wins', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();
    expect(controller.state, CommunityState.signedOut);

    auth.signInAs = 'a';
    api.profile = reader(id: 'a', name: 'Alice');
    final hold = api.holdNext('myProfile');
    final seen = <String?>[];
    controller.addListener(() => seen.add(controller.profile?.name));

    final signingIn = controller.signIn(SignInProvider.google);
    await pumpEventQueue();
    expect(api.count('myProfile'), 1);

    // Another account becomes current while A's profile is still loading.
    api.profile = reader(id: 'b', name: 'Bob');
    auth.signedInAs('b');
    await pumpEventQueue();

    hold.complete();

    expect(await signingIn, isFalse);
    expect(controller.state, CommunityState.member);
    expect(controller.profile?.name, 'Bob');
    expect(seen, isNot(contains('Alice')));
  });

  test(
    'a cancelled sign-in that switched accounts shows the new account',
    () async {
      api.feedPosts = [post('p1')];
      final controller = await started();
      expect(controller.state, CommunityState.signedOut);
      auth.signedIn = false;
      api.profile = reader(id: 'b', name: 'Bob');

      final hold = auth.holdSignIn = Completer<void>();
      final signingIn = controller.signIn(SignInProvider.google);
      await pumpEventQueue();
      auth.userId = 'b';
      hold.complete();

      expect(await signingIn, isFalse);
      expect(controller.state, CommunityState.member);
      expect(controller.profile?.name, 'Bob');
    },
  );

  test('a cancelled sign-in clears a session auth silently dropped', () async {
    api.feedPosts = [post('p1')];
    api.profile = reader(id: 'a', name: 'Ann');
    auth.userId = 'a';
    final controller = await started();
    expect(controller.state, CommunityState.member);
    auth.signedIn = false;

    final hold = auth.holdSignIn = Completer<void>();
    final signingIn = controller.signIn(SignInProvider.google);
    await pumpEventQueue();
    auth.userId = null; // no null event is delivered
    hold.complete();

    expect(await signingIn, isFalse);
    expect(controller.state, CommunityState.signedOut);
    expect(controller.profile, isNull);
  });

  test('a sign-in that throws still shows the account auth moved to', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();
    api.profile = reader(id: 'b', name: 'Bob');
    auth.signInFailure = const CommunityException(CommunityFailure.unavailable);

    final hold = auth.holdSignIn = Completer<void>();
    final signingIn = controller.signIn(SignInProvider.google);
    await pumpEventQueue();
    auth.userId = 'b';
    hold.complete();

    await expectLater(signingIn, throwsA(isA<CommunityException>()));

    expect(controller.state, CommunityState.member);
    expect(controller.profile?.name, 'Bob');
  });

  test('events during a sign-in do not beat the session it establishes', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'a';
    api.profile = reader(id: 'a', name: 'Alice');
    final controller = await started();
    expect(controller.profile?.name, 'Alice');

    auth.signInAs = 'a';
    final hold = api.holdNext('myProfile');
    final signingIn = controller.signIn(SignInProvider.google);
    await pumpEventQueue();

    // A different account's event, then A's again, while the load is in flight.
    api.profile = reader(id: 'b', name: 'Bob');
    auth.emitUserIdChange('b');
    auth.emitUserIdChange('a');
    await pumpEventQueue();

    hold.complete();

    expect(await signingIn, isTrue);
    expect(controller.profile?.name, 'Alice');

    // A later switch still loads the other account.
    auth.signedInAs('b');
    await pumpEventQueue();

    expect(controller.state, CommunityState.member);
    expect(controller.profile?.name, 'Bob');
  });

  test('a normal sign-in loads its account once', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();
    api.profile = reader();

    expect(await controller.signIn(SignInProvider.google), isTrue);

    expect(api.count('myProfile'), 1);
    expect(controller.state, CommunityState.member);
    expect(controller.profile?.name, 'Grace');
  });

  test('a second sign-in while one is in flight does nothing', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();
    api.profile = reader();
    final hold = auth.holdSignIn = Completer<void>();

    final first = controller.signIn(SignInProvider.google);
    final second = await controller.signIn(SignInProvider.apple);

    expect(second, isFalse);
    expect(auth.signIns, [SignInProvider.google]);

    hold.complete();

    expect(await first, isTrue);
    expect(auth.signIns, [SignInProvider.google]);
  });

  test('unconfigured controller ignores every action', () async {
    final controller = CommunityController.unconfigured();
    addTearDown(controller.dispose);

    await controller.start();
    await controller.refresh();
    await controller.loadMore();
    expect(await controller.signIn(SignInProvider.google), isFalse);
    await controller.saveProfile(name: 'Grace', avatar: 0);
    await controller.react('p1', Reaction.amen);
    await controller.hidePost('p1');
    await controller.hidePerson('u1');
    await controller.deletePost('p1');
    await controller.share('set:peace');
    await controller.signOut();
    await controller.deleteAccount();

    expect(controller.state, CommunityState.unconfigured);
    expect(controller.posts, isEmpty);
    expect(controller.profile, isNull);
    expect(controller.postedCodes, isEmpty);
    expect(controller.providers, isEmpty);
    expect(controller.hasMore, isFalse);
    expect(controller.loadingMore, isFalse);
  });
  // Every change is made for the account that started it (owner rule
  // 2026-12-03): a request held across an account switch neither blocks nor
  // joins the next account's own tap, names its own account to the server
  // (p_as), and changes nothing for the next account when it lands.
  final crossAccount =
      <String, (String, Future<void> Function(CommunityController))>{
        'saveProfile': (
          'setProfile',
          (c) => c.saveProfile(name: 'Ada', avatar: 1),
        ),
        'share': ('createPost', (c) => c.share('set:light')),
        'react': ('react', (c) => c.react('p1', Reaction.amen)),
        'hidePost': ('hidePost', (c) => c.hidePost('p1')),
        'hidePerson': ('hidePerson', (c) => c.hidePerson('u2')),
        'deletePost': ('deletePost', (c) => c.deletePost('p1')),
        'unhidePerson': ('unhidePerson', (c) => c.unhidePerson('u2')),
        'deleteAccount': ('deleteAccount', (c) => c.deleteAccount()),
        'adminSetHidden': (
          'adminSetHidden',
          (c) => c.adminSetHidden('p1', true),
        ),
        'adminDeletePost': ('adminDeletePost', (c) => c.adminDeletePost('p1')),
        'adminResetName': (
          'adminResetName',
          (c) => c.adminResetName('u2', lock: false),
        ),
      };
  // The changes whose second tap joins or waits for the first one in flight;
  // a removal has no such hold, so a repeat goes out again.
  const holds = {
    'saveProfile',
    'share',
    'react',
    'unhidePerson',
    'deleteAccount',
    'adminSetHidden',
    'adminDeletePost',
    'adminResetName',
  };
  for (final MapEntry(key: name, value: (method, act))
      in crossAccount.entries) {
    for (final stale in [null, CommunityFailure.signedOut]) {
      test('$name held across an account switch belongs to its account'
          '${stale == null ? '' : ' (stale ${stale.name})'}', () async {
        api.feedPosts = [post('p1'), post('p2', author: 'u2')];
        auth.userId = 'me';
        api.profile = reader();
        final controller = await started();
        final holdA = api.holdNext(method);

        final first = act(controller).then((_) {}, onError: (Object _) {});
        await pumpEventQueue();
        api.profile = reader(id: 'b', name: 'Bob');
        api.postCodes = {'set:peace'};
        auth.signedInAs('b');
        await pumpEventQueue();
        expect(controller.profile?.name, 'Bob');

        // B's own tap goes out on its own and stays out.
        final holdB = api.holdNext(method);
        final second = act(controller).then((_) {}, onError: (Object _) {});
        await pumpEventQueue();
        expect(api.callsOf(method).map((c) => c.caller), ['me', 'b']);

        final signOuts = auth.signOuts;
        final state = controller.state;
        final profile = controller.profile?.name;
        final posted = controller.postedCodes;
        List<Object?> rows() => [
          for (final p in controller.posts)
            (p.id, p.mine, p.counts.values.join()),
        ];
        final posts = rows();
        final feeds = api.count('feed');

        // A's answer lands first, as a success or as a stale failure.
        if (stale != null) api.failNext(method, CommunityException(stale));
        holdA.complete();
        await first;
        await pumpEventQueue();

        // It changes nothing for B...
        expect(auth.signOuts, signOuts);
        expect(controller.state, state);
        expect(controller.profile?.name, profile);
        expect(controller.postedCodes, posted);
        expect(rows(), posts);
        expect(api.count('feed'), feeds);
        // ...and does not free B's hold: a third tap still waits for B's.
        if (holds.contains(name)) {
          await act(controller)
              .then<void>((_) {}, onError: (Object _) {})
              .timeout(const Duration(milliseconds: 1), onTimeout: () {});
          await pumpEventQueue();
          expect(api.count(method), 2);
        }

        holdB.complete();
        await second;
        await pumpEventQueue();
      });
    }
  }

  test(
    'a page asked for during a refresh waits for the new first page',
    () async {
      api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
      final controller = await started();
      final first = api.holdNext('feed');

      final refreshing = controller.refresh();
      await pumpEventQueue();
      await controller.loadMore();
      // The old cursor is about to be replaced, so no page leaves with it.
      expect(api.count('feed'), 2);

      first.complete();
      await refreshing;
      await controller.loadMore();
      expect(api.count('feed'), 3);
      expect(controller.posts.map((p) => p.id).toSet(), hasLength(40));
    },
  );

  test('a sign-in is not a member until its own profile loads', () async {
    api.feedPosts = [post('p1')];
    final controller = await started();
    expect(controller.state, CommunityState.signedOut);
    api.profile = reader();
    final load = api.holdNext('myProfile');

    final signingIn = controller.signIn(SignInProvider.google);
    await pumpEventQueue();
    expect(controller.state, CommunityState.loading);

    load.complete();
    expect(await signingIn, isTrue);
    expect(controller.state, CommunityState.member);
  });
  test('a superseded page that reports signedOut ends nothing', () async {
    api.feedPosts = [post('p1')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    final old = api.holdNext('feed');

    final first = controller.refresh();
    await pumpEventQueue();
    await controller.refresh();
    api.failNext('feed', const CommunityException(CommunityFailure.signedOut));
    old.complete();
    await first;

    expect(controller.state, CommunityState.member);
    expect(auth.signOuts, 0);
    expect(controller.posts.map((p) => p.id), ['p1']);
  });

  test('an account reload owns the first page against a refresh', () async {
    api.feedPosts = [for (var i = 1; i <= 45; i++) post('p$i')];
    auth.userId = 'me';
    api.profile = reader();
    final controller = await started();
    final profileHold = api.holdNext('myProfile');
    api.profile = reader(id: 'b', name: 'Bob');
    auth.signedInAs('b');
    await pumpEventQueue();
    await controller.refresh();

    final reloadHold = api.holdNext('feed');
    profileHold.complete();
    await pumpEventQueue();
    final feeds = api.count('feed');
    await controller.loadMore();
    // The account's own first page is on its way; no page leaves before it.
    expect(api.count('feed'), feeds);

    reloadHold.complete();
    await pumpEventQueue();
    await controller.loadMore();
    expect(api.count('feed'), feeds + 1);
    expect(controller.posts.map((p) => p.id).toSet(), hasLength(40));
  });
}
