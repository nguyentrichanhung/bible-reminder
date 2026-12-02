import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/milestones.dart';
import 'community_api.dart';

/// Runs one RPC. Production passes
/// `(fn, params) => Supabase.instance.client.rpc(fn, params: params)`.
typedef Rpc = Future<dynamic> Function(String fn, Map<String, dynamic> params);

const _messageFailures = <String, CommunityFailure>{
  'not_signed_in': CommunityFailure.signedOut,
  'no_profile': CommunityFailure.noProfile,
  'name_length': CommunityFailure.nameLength,
  'name_not_allowed': CommunityFailure.nameNotAllowed,
  'name_locked': CommunityFailure.nameLocked,
  'already_posted': CommunityFailure.alreadyPosted,
  'not_allowed': CommunityFailure.notAllowed,
  // A request that reached the server under another session's token; the
  // account that started it has already moved on, so it is never a sign-out.
  'wrong_account': CommunityFailure.unknown,
  'unknown_code': CommunityFailure.unknown,
  'bad_kind': CommunityFailure.unknown,
  'bad_sort': CommunityFailure.unknown,
  'bad_avatar': CommunityFailure.unknown,
};

const _reactionWire = <Reaction, String>{
  Reaction.amen: 'amen',
  Reaction.wellDone: 'well_done',
  Reaction.keepGoing: 'keep_going',
};

/// HTTP reason phrases that mean the server, not the request, failed.
const _serverReasonPhrases = {
  'internal server error',
  'not implemented',
  'bad gateway',
  'service unavailable',
  'gateway timeout',
  'http version not supported',
  'variant also negotiates',
  'insufficient storage',
  'loop detected',
  'not extended',
  'network authentication required',
};

class SupabaseCommunityApi implements CommunityApi {
  SupabaseCommunityApi(this._rpc);

  final Rpc _rpc;

  @override
  Future<FeedPage> feed({FeedCursor? before, int limit = 20}) async {
    final data = await _call('feed', {
      'p_before_created': before?.createdAt.toIso8601String(),
      'p_before_id': before?.id,
      'p_limit': limit,
    });
    return _decode(() {
      final rows = (data as List).cast<Map<String, dynamic>>();
      final posts = <FeedPost>[];
      for (final row in rows) {
        // A newer app may post a code this build cannot describe; drop it.
        try {
          kindOf(row['code'] as String);
        } on ArgumentError {
          continue;
        }
        posts.add(_postOf(row));
      }
      // Paging follows the server page, not the rows left after dropping.
      final last = rows.isEmpty ? null : rows.last;
      return FeedPage(
        posts: posts,
        rawCount: rows.length,
        cursor: last == null
            ? null
            : FeedCursor(
                createdAt: DateTime.parse(last['created_at'] as String),
                id: last['id'] as String,
              ),
      );
    });
  }

  @override
  Future<Profile?> myProfile() async {
    final data = await _call('my_profile', {});
    return _decode(() {
      final rows = data as List;
      if (rows.isEmpty) return null;
      return _profileOf(rows.first as Map<String, dynamic>);
    });
  }

  @override
  Future<Profile> setProfile(
    String caller, {
    required String name,
    required int avatar,
  }) async {
    final data = await _call('set_profile', {
      'p_as': caller,
      'p_name': name,
      'p_avatar': avatar,
    });
    return _decode(
      () => _profileOf((data as List).first as Map<String, dynamic>),
    );
  }

  @override
  Future<Set<String>> myPostCodes() async {
    final data = await _call('my_post_codes', {});
    return _decode(() => (data as List).cast<String>().toSet());
  }

  @override
  Future<void> createPost(String caller, String code) async {
    await _call('create_post', {'p_as': caller, 'p_code': code});
  }

  @override
  Future<void> deletePost(String caller, String postId) async {
    await _call('delete_post', {'p_as': caller, 'p_post': postId});
  }

  @override
  Future<void> react(String caller, String postId, Reaction? reaction) async {
    await _call('react', {
      'p_as': caller,
      'p_post': postId,
      'p_kind': reaction == null ? null : _reactionWire[reaction],
    });
  }

  @override
  Future<void> hidePost(String caller, String postId) async {
    await _call('hide_post', {'p_as': caller, 'p_post': postId});
  }

  @override
  Future<void> hidePerson(String caller, String userId) async {
    await _call('hide_person', {'p_as': caller, 'p_user': userId});
  }

  @override
  Future<void> unhidePerson(String caller, String userId) async {
    await _call('unhide_person', {'p_as': caller, 'p_user': userId});
  }

  @override
  Future<List<HiddenPerson>> hiddenPeople() async {
    final data = await _call('hidden_people', {});
    return _decode(
      () => [
        for (final row in (data as List).cast<Map<String, dynamic>>())
          HiddenPerson(
            id: row['id'] as String,
            name: row['name'] as String,
            avatar: row['avatar'] as int,
          ),
      ],
    );
  }

  @override
  Future<void> deleteAccount(String caller) async {
    await _call('delete_account', {'p_as': caller});
  }

  @override
  Future<List<AdminPost>> adminPosts({
    required AdminSort sort,
    int offset = 0,
    int limit = 50,
  }) async {
    final data = await _call('admin_posts', {
      'p_sort': sort == AdminSort.newest ? 'newest' : 'most_hidden',
      'p_offset': offset,
      'p_limit': limit,
    });
    return _decode(
      () => [
        for (final row in (data as List).cast<Map<String, dynamic>>())
          AdminPost(
            id: row['id'] as String,
            authorId: row['author'] as String,
            authorName: row['author_name'] as String,
            code: row['code'] as String,
            createdAt: DateTime.parse(row['created_at'] as String),
            hiddenByAdmin: row['hidden_by_admin'] as bool,
            hiddenBy: row['hidden_by'] as int,
            authorNameLocked: row['author_name_locked'] as bool,
          ),
      ],
    );
  }

  @override
  Future<void> adminSetHidden(String caller, String postId, bool hidden) async {
    await _call('admin_set_hidden', {
      'p_as': caller,
      'p_post': postId,
      'p_hidden': hidden,
    });
  }

  @override
  Future<void> adminDeletePost(String caller, String postId) async {
    await _call('admin_delete_post', {'p_as': caller, 'p_post': postId});
  }

  @override
  Future<String> adminResetName(
    String caller,
    String userId, {
    required bool lock,
  }) async {
    final data = await _call('admin_reset_name', {
      'p_as': caller,
      'p_user': userId,
      'p_lock': lock,
    });
    return _decode(() => data as String);
  }

  Future<dynamic> _call(String fn, Map<String, dynamic> params) async {
    try {
      return await _rpc(fn, params);
    } on PostgrestException catch (error) {
      throw _failureOf(error);
    } on ClientException {
      throw const CommunityException(CommunityFailure.unavailable);
    } on IOException {
      // SocketException, HandshakeException and HttpException are all here.
      throw const CommunityException(CommunityFailure.unavailable);
    } on TimeoutException {
      throw const CommunityException(CommunityFailure.unavailable);
    } on AuthRetryableFetchException {
      // The token refresh before the call could not reach the server.
      throw const CommunityException(CommunityFailure.unavailable);
    } on AuthException {
      // The client aborts a call when its expired session can't be refreshed.
      throw const CommunityException(CommunityFailure.signedOut);
    } catch (_) {
      // Anything else the client raises while reading a response, a JSON
      // decode for one, is likewise the server's answer and not a new failure.
      throw const CommunityException(CommunityFailure.unknown);
    }
  }

  /// Decodes one response. A wrong type, a missing column or a failed cast is
  /// the server's shape, not a failure the screens know, so it leaves as
  /// unknown (R20).
  T _decode<T>(T Function() decode) {
    try {
      return decode();
    } catch (_) {
      throw const CommunityException(CommunityFailure.unknown);
    }
  }

  CommunityException _failureOf(PostgrestException error) {
    final message = error.message;
    if (message.startsWith('name_too_soon:')) {
      return CommunityException(
        CommunityFailure.nameTooSoon,
        retryAt: DateTime.tryParse(message.substring('name_too_soon:'.length)),
      );
    }
    for (final entry in _messageFailures.entries) {
      if (message.startsWith(entry.key)) {
        return CommunityException(entry.value);
      }
    }
    // Auth failures arrive as a JWT error, a revoked execute grant, or a bare
    // HTTP 401/5xx status in `code` when the body carries no Postgres code.
    if (error.code == 'PGRST301' ||
        error.code == '42501' ||
        error.code == '401' ||
        message.startsWith('permission denied for function')) {
      return const CommunityException(CommunityFailure.signedOut);
    }
    final status = int.tryParse(error.code ?? '');
    if (status != null && status >= 500 && status < 600) {
      return const CommunityException(CommunityFailure.unavailable);
    }
    // postgrest prefers a JSON body's `code` over the HTTP status and keeps the
    // status text in `details`, so a 5xx also shows up as a PGRST0xx database
    // failure or as its reason phrase.
    if ((error.code?.startsWith('PGRST0') ?? false) ||
        (error.details is String &&
            _serverReasonPhrases.contains(
              (error.details as String).toLowerCase(),
            ))) {
      return const CommunityException(CommunityFailure.unavailable);
    }
    return const CommunityException(CommunityFailure.unknown);
  }

  Profile _profileOf(Map<String, dynamic> row) => Profile(
    id: row['id'] as String,
    name: row['name'] as String,
    avatar: row['avatar'] as int,
    isAdmin: row['is_admin'] as bool,
    nameLocked: row['name_locked'] as bool,
    nameChangedAt: switch (row['name_changed_at']) {
      final String value => DateTime.parse(value),
      _ => null,
    },
  );

  FeedPost _postOf(Map<String, dynamic> row) => FeedPost(
    id: row['id'] as String,
    authorId: row['author'] as String,
    authorName: row['author_name'] as String,
    authorAvatar: row['author_avatar'] as int,
    code: row['code'] as String,
    createdAt: DateTime.parse(row['created_at'] as String),
    counts: {
      Reaction.amen: row['amen'] as int,
      Reaction.wellDone: row['well_done'] as int,
      Reaction.keepGoing: row['keep_going'] as int,
    },
    mine: _reactionOf(row['my_reaction'] as String?),
    isMine: row['is_mine'] as bool,
  );

  Reaction? _reactionOf(String? wire) => switch (wire) {
    'amen' => Reaction.amen,
    'well_done' => Reaction.wellDone,
    'keep_going' => Reaction.keepGoing,
    _ => null,
  };
}
