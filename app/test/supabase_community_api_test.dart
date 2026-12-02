import 'dart:io';

import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/supabase_community_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Every SQL parameter name the server accepts.
const _paramNames = {
  'p_as',
  'p_name',
  'p_avatar',
  'p_code',
  'p_post',
  'p_kind',
  'p_user',
  'p_hidden',
  'p_lock',
  'p_sort',
  'p_offset',
  'p_limit',
  'p_before_created',
  'p_before_id',
};

Map<String, dynamic> _row({
  String id = 'post-1',
  String author = 'user-1',
  String authorName = 'Ada',
  int authorAvatar = 2,
  String code = 'painting:seed',
  String createdAt = '2026-12-01T10:00:00Z',
  int amen = 0,
  int wellDone = 0,
  int keepGoing = 0,
  String? myReaction,
  bool isMine = false,
}) => {
  'id': id,
  'author': author,
  'author_name': authorName,
  'author_avatar': authorAvatar,
  'code': code,
  'created_at': createdAt,
  'amen': amen,
  'well_done': wellDone,
  'keep_going': keepGoing,
  'my_reaction': myReaction,
  'is_mine': isMine,
};

Map<String, dynamic> _profileRow() => {
  'id': 'user-1',
  'name': 'Ada',
  'avatar': 2,
  'is_admin': false,
  'name_locked': false,
  'name_changed_at': null,
};

Matcher _unknown() => isA<CommunityException>().having(
  (error) => error.failure,
  'failure',
  CommunityFailure.unknown,
);

void main() {
  test('only codes and ids leave the phone', () async {
    final calls = <(String, Map<String, dynamic>)>[];
    final api = SupabaseCommunityApi((fn, params) async {
      calls.add((fn, params));
      return switch (fn) {
        'feed' ||
        'my_profile' ||
        'my_post_codes' ||
        'hidden_people' ||
        'admin_posts' => <Map<String, dynamic>>[],
        'create_post' => 'post-1',
        'set_profile' => [_profileRow()],
        'admin_reset_name' => 'Reader 1234',
        _ => null,
      };
    });

    final requests = <Future<void> Function()>[
      api.feed,
      api.myProfile,
      () => api.setProfile('me', name: 'Ada', avatar: 2),
      api.myPostCodes,
      () => api.createPost('me', 'painting:seed'),
      () => api.deletePost('me', 'post-1'),
      () => api.react('me', 'post-1', Reaction.amen),
      () => api.hidePost('me', 'post-1'),
      () => api.hidePerson('me', 'user-1'),
      () => api.unhidePerson('me', 'user-1'),
      api.hiddenPeople,
      () => api.deleteAccount('me'),
      () => api.adminPosts(sort: AdminSort.newest),
      () => api.adminSetHidden('me', 'post-1', true),
      () => api.adminDeletePost('me', 'post-1'),
      () => api.adminResetName('me', 'user-1', lock: true),
    ];
    for (final request in requests) {
      await request();
    }

    expect(calls, hasLength(requests.length));
    // Every change names the account it was started for (p_as); reads don't.
    const changes = {
      'set_profile',
      'create_post',
      'delete_post',
      'react',
      'hide_post',
      'hide_person',
      'unhide_person',
      'delete_account',
      'admin_set_hidden',
      'admin_delete_post',
      'admin_reset_name',
    };
    for (final (fn, params) in calls) {
      expect(
        params['p_as'],
        changes.contains(fn) ? 'me' : isNull,
        reason: '$fn p_as',
      );
    }
    for (final (fn, params) in calls) {
      expect(
        params.keys.every(_paramNames.contains),
        isTrue,
        reason: '$fn sends unexpected keys: ${params.keys}',
      );
    }

    const goal = 37;
    const minutes = 2281;
    const readerPackage = 'vn.biblereminder.testreader';
    for (final (fn, params) in calls) {
      for (final value in params.values) {
        expect(
          value,
          isNot(anyOf(goal, minutes, readerPackage)),
          reason: '$fn sent private usage data',
        );
      }
    }
  });

  test('feed parses rows and skips unknown codes', () async {
    final api = SupabaseCommunityApi(
      (fn, params) async => <Map<String, dynamic>>[
        _row(
          amen: 3,
          wellDone: 4,
          keepGoing: 5,
          myReaction: 'well_done',
          isMine: true,
        ),
        _row(id: 'post-2', code: 'badge:moon'),
        _row(id: 'post-3', code: 'hours:10', createdAt: '2026-11-30T08:00:00Z'),
      ],
    );

    final page = await api.feed();
    final posts = page.posts;

    expect(posts.map((post) => post.code), ['painting:seed', 'hours:10']);
    // The page follows the server rows, including the code it dropped (R32).
    expect(page.rawCount, 3);
    expect(page.cursor?.id, 'post-3');
    final first = posts.first;
    expect(first.id, 'post-1');
    expect(first.authorId, 'user-1');
    expect(first.authorName, 'Ada');
    expect(first.authorAvatar, 2);
    expect(first.createdAt, DateTime.utc(2026, 12, 1, 10));
    expect(first.counts, {
      Reaction.amen: 3,
      Reaction.wellDone: 4,
      Reaction.keepGoing: 5,
    });
    expect(first.mine, Reaction.wellDone);
    expect(first.isMine, isTrue);

    final last = posts.last;
    expect(last.counts[Reaction.keepGoing], 0);
    expect(last.mine, isNull);
    expect(last.isMine, isFalse);
  });

  test(
    'a page with only unknown codes still reports the server page',
    () async {
      final api = SupabaseCommunityApi(
        (fn, params) async => <Map<String, dynamic>>[
          for (var i = 0; i < 20; i++)
            _row(
              id: 'post-$i',
              code: 'badge:moon',
              createdAt: '2026-12-01T10:00:${i.toString().padLeft(2, '0')}Z',
            ),
        ],
      );

      final page = await api.feed();

      expect(page.posts, isEmpty);
      expect(page.rawCount, 20);
      expect(page.cursor?.id, 'post-19');
    },
  );

  test('feed sends the keyset cursor', () async {
    Map<String, dynamic>? sent;
    final api = SupabaseCommunityApi((fn, params) async {
      sent = params;
      return <Map<String, dynamic>>[];
    });
    final cursor = FeedCursor(
      createdAt: DateTime.utc(2026, 12, 1, 10),
      id: 'post-9',
    );

    await api.feed(before: cursor);

    expect(sent!['p_before_created'], '2026-12-01T10:00:00.000Z');
    expect(sent!['p_before_id'], 'post-9');
    expect(sent!['p_limit'], 20);
  });

  test('errors map to failures', () async {
    final cases = <(Object, CommunityFailure, DateTime?)>[
      (
        PostgrestException(message: 'name_too_soon:2026-12-31T00:00:00Z'),
        CommunityFailure.nameTooSoon,
        DateTime.utc(2026, 12, 31),
      ),
      (
        PostgrestException(message: 'name_locked'),
        CommunityFailure.nameLocked,
        null,
      ),
      (
        PostgrestException(message: 'already_posted'),
        CommunityFailure.alreadyPosted,
        null,
      ),
      (
        PostgrestException(message: 'JWT expired', code: 'PGRST301'),
        CommunityFailure.signedOut,
        null,
      ),
      (
        PostgrestException(
          message: 'permission denied for function feed',
          code: '42501',
        ),
        CommunityFailure.signedOut,
        null,
      ),
      (const SocketException('offline'), CommunityFailure.unavailable, null),
      // postgrest prefers the JSON `code` over the HTTP status and keeps the
      // reason phrase in `details`, so a JSON 5xx must still be unavailable.
      (
        const PostgrestException(
          message: 'upstream failed',
          code: 'PGRST000',
          details: 'Service Unavailable',
        ),
        CommunityFailure.unavailable,
        null,
      ),
      (
        const PostgrestException(
          message: '<html>503 Service Unavailable</html>',
          code: '503',
          details: 'Service Unavailable',
        ),
        CommunityFailure.unavailable,
        null,
      ),
      (
        PostgrestException(message: 'Internal Server Error', code: 'PGRST000'),
        CommunityFailure.unavailable,
        null,
      ),
      (
        PostgrestException(
          message: 'database error',
          code: 'XX000',
          details: 'Bad Gateway',
        ),
        CommunityFailure.unavailable,
        null,
      ),
      (
        ClientException('connection closed'),
        CommunityFailure.unavailable,
        null,
      ),
      (HttpException('connection closed'), CommunityFailure.unavailable, null),
      (
        HandshakeException('bad certificate'),
        CommunityFailure.unavailable,
        null,
      ),
      (PostgrestException(message: 'boom'), CommunityFailure.unknown, null),
      // The client's token refresh before the call.
      (
        AuthRetryableFetchException(message: 'offline'),
        CommunityFailure.unavailable,
        null,
      ),
      (
        AuthApiException('Invalid Refresh Token', statusCode: '400'),
        CommunityFailure.signedOut,
        null,
      ),
      // A raw error from the client's own response decoding.
      (const FormatException('bad json'), CommunityFailure.unknown, null),
    ];

    for (final (error, failure, retryAt) in cases) {
      final api = SupabaseCommunityApi((fn, params) async => throw error);
      try {
        await api.feed();
        fail('$error did not throw');
      } on CommunityException catch (caught) {
        expect(caught.failure, failure, reason: '$error');
        expect(caught.retryAt, retryAt, reason: '$error');
      }
    }
  });

  test('a malformed profile row becomes an unknown failure', () async {
    final api = SupabaseCommunityApi(
      (fn, params) async => <Map<String, dynamic>>[
        // Missing the avatar and flags the app reads.
        {'id': 'user-1', 'name': 'Ada'},
      ],
    );

    await expectLater(api.myProfile(), throwsA(_unknown()));
  });

  test('a malformed posted-codes result becomes an unknown failure', () async {
    final api = SupabaseCommunityApi(
      (fn, params) async => {'codes': <String>[]},
    );

    await expectLater(api.myPostCodes(), throwsA(_unknown()));
  });

  test('a malformed feed row becomes an unknown failure', () async {
    final row = _row()..remove('amen');
    final api = SupabaseCommunityApi((fn, params) async => [row]);

    await expectLater(api.feed(), throwsA(_unknown()));
  });

  test('react sends null to remove', () async {
    final calls = <(String, Map<String, dynamic>)>[];
    final api = SupabaseCommunityApi((fn, params) async {
      calls.add((fn, params));
      return null;
    });

    await api.react('me', 'post-1', null);

    expect(calls.single.$1, 'react');
    expect(calls.single.$2, {'p_as': 'me', 'p_post': 'post-1', 'p_kind': null});
  });
}
