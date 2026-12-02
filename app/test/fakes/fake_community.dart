import 'dart:async';

import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_auth.dart';

/// One recorded call: the method name and its arguments.
class ApiCall {
  const ApiCall(this.method, this.args, {this.caller});

  final String method;
  final Map<String, Object?> args;

  /// The account a change was made for (p_as); null for reads.
  final String? caller;

  @override
  String toString() => '$method($args)';
}

/// A scriptable [CommunityApi] shared by the Community tests.
///
/// [failures] and [errors] are keyed by method name: `feed`, `myProfile`,
/// `setProfile`, `myPostCodes`, `createPost`, `deletePost`, `react`,
/// `hidePost`, `hidePerson`, `unhidePerson`, `hiddenPeople`, `deleteAccount`,
/// `adminPosts`, `adminSetHidden`, `adminDeletePost` and `adminResetName`.
/// [holdNext] takes the same names.
class FakeCommunityApi implements CommunityApi {
  /// The whole feed, newest first; [feed] pages through it with [FeedCursor].
  List<FeedPost> feedPosts = const [];
  Profile? profile;
  Set<String> postCodes = {};
  List<HiddenPerson> hidden = [];
  List<AdminPost> adminFeed = [];

  /// The name [adminResetName] gives the member.
  String resetName = 'Reader 4821';

  /// Thrown by the named method instead of its result.
  final failures = <String, CommunityException>{};

  /// Thrown as-is, for errors the API itself does not wrap.
  final errors = <String, Object>{};

  /// Answers the next [feed] call with this page, the way a server page of
  /// rows this build cannot show reaches the controller (R32).
  FeedPage? pageOverride;

  final _holds = <String, List<Completer<void>>>{};
  final _nextErrors = <String, List<Object>>{};

  final calls = <ApiCall>[];

  /// Makes the next call to [method] wait for the returned completer.
  Completer<void> holdNext(String method) {
    final hold = Completer<void>();
    (_holds[method] ??= []).add(hold);
    return hold;
  }

  /// Makes only the next call to [method] throw [error].
  void failNext(String method, Object error) {
    (_nextErrors[method] ??= []).add(error);
  }

  int count(String method) => calls.where((c) => c.method == method).length;

  List<ApiCall> callsOf(String method) =>
      calls.where((c) => c.method == method).toList();

  Future<void> _begin(
    String method, [
    Map<String, Object?> args = const {},
    String? caller,
  ]) async {
    calls.add(ApiCall(method, args, caller: caller));
    final queue = _holds[method];
    if (queue != null && queue.isNotEmpty) await queue.removeAt(0).future;
    final next = _nextErrors[method];
    final error = (next != null && next.isNotEmpty)
        ? next.removeAt(0)
        : errors[method] ?? failures[method];
    if (error != null) throw error;
  }

  @override
  Future<FeedPage> feed({FeedCursor? before, int limit = 20}) async {
    await _begin('feed', {'before': before, 'limit': limit});
    final override = pageOverride;
    if (override != null) {
      pageOverride = null;
      return override;
    }
    final at = before == null
        ? -1
        : feedPosts.indexWhere((post) => post.id == before.id);
    final rows = feedPosts.skip(at + 1).take(limit).toList();
    final last = rows.isEmpty ? null : rows.last;
    return FeedPage(
      posts: rows,
      rawCount: rows.length,
      cursor: last == null
          ? null
          : FeedCursor(createdAt: last.createdAt, id: last.id),
    );
  }

  @override
  Future<Profile?> myProfile() async {
    // The value when the call was made, the way a server answers for the
    // account that asked even if another one signs in meanwhile.
    final profile = this.profile;
    await _begin('myProfile');
    return profile;
  }

  @override
  Future<Profile> setProfile(
    String caller, {
    required String name,
    required int avatar,
  }) async {
    await _begin('setProfile', {'name': name, 'avatar': avatar}, caller);
    final current = profile;
    return profile = current == null
        ? Profile(
            id: 'me',
            name: name,
            avatar: avatar,
            isAdmin: false,
            nameLocked: false,
            nameChangedAt: null,
          )
        : Profile(
            id: current.id,
            name: name,
            avatar: avatar,
            isAdmin: current.isAdmin,
            nameLocked: current.nameLocked,
            nameChangedAt: current.nameChangedAt,
          );
  }

  @override
  Future<Set<String>> myPostCodes() async {
    await _begin('myPostCodes');
    return {...postCodes};
  }

  @override
  Future<void> createPost(String caller, String code) async {
    await _begin('createPost', {'code': code}, caller);
    postCodes.add(code);
  }

  @override
  Future<void> deletePost(String caller, String postId) async {
    await _begin('deletePost', {'postId': postId}, caller);
    feedPosts = [
      for (final post in feedPosts)
        if (post.id != postId) post,
    ];
  }

  @override
  Future<void> react(String caller, String postId, Reaction? reaction) async {
    await _begin('react', {'postId': postId, 'reaction': reaction}, caller);
  }

  @override
  Future<void> hidePost(String caller, String postId) async {
    await _begin('hidePost', {'postId': postId}, caller);
  }

  @override
  Future<void> hidePerson(String caller, String userId) async {
    await _begin('hidePerson', {'userId': userId}, caller);
  }

  @override
  Future<void> unhidePerson(String caller, String userId) async {
    await _begin('unhidePerson', {'userId': userId}, caller);
  }

  @override
  Future<List<HiddenPerson>> hiddenPeople() async {
    await _begin('hiddenPeople');
    return [...hidden];
  }

  @override
  Future<void> deleteAccount(String caller) async {
    await _begin('deleteAccount', const {}, caller);
  }

  @override
  Future<List<AdminPost>> adminPosts({
    required AdminSort sort,
    int offset = 0,
    int limit = 50,
  }) async {
    // The list as it stood when the call was made: a server answers the page
    // it already had even if a later call changes the rows meanwhile.
    final page = adminFeed.skip(offset).take(limit).toList();
    await _begin('adminPosts', {
      'sort': sort,
      'offset': offset,
      'limit': limit,
    });
    return page;
  }

  @override
  Future<void> adminSetHidden(String caller, String postId, bool hidden) async {
    await _begin('adminSetHidden', {
      'postId': postId,
      'hidden': hidden,
    }, caller);
  }

  @override
  Future<void> adminDeletePost(String caller, String postId) async {
    await _begin('adminDeletePost', {'postId': postId}, caller);
    adminFeed = [
      for (final post in adminFeed)
        if (post.id != postId) post,
    ];
  }

  @override
  Future<String> adminResetName(
    String caller,
    String userId, {
    required bool lock,
  }) async {
    await _begin('adminResetName', {'userId': userId, 'lock': lock}, caller);
    adminFeed = [
      for (final post in adminFeed)
        post.authorId == userId
            ? post.copyWith(
                authorName: resetName,
                authorNameLocked: post.authorNameLocked || lock,
              )
            : post,
    ];
    return resetName;
  }
}

/// A scriptable [CommunityAuth]. [signedInAs] pushes a session change, the way
/// Supabase does on another device.
class FakeCommunityAuth implements CommunityAuth {
  FakeCommunityAuth({this.userId});

  @override
  String? userId;

  @override
  List<SignInProvider> providers = const [SignInProvider.google];

  /// False models the user cancelling the sign-in sheet.
  bool signedIn = true;

  /// The user id [signIn] establishes.
  String signInAs = 'me';

  CommunityException? signInFailure;
  CommunityException? signOutFailure;

  /// When set, [signOut] waits for it before returning.
  Completer<void>? holdSignOut;

  /// When set, [signIn] waits for it before returning.
  Completer<void>? holdSignIn;

  final signIns = <SignInProvider>[];
  int signOuts = 0;

  final _changes = StreamController<String?>.broadcast();

  @override
  Stream<String?> get userIdChanges => _changes.stream;

  @override
  Future<bool> signIn(SignInProvider provider) async {
    signIns.add(provider);
    final hold = holdSignIn;
    if (hold != null) await hold.future;
    final failure = signInFailure;
    if (failure != null) throw failure;
    if (!signedIn) return false;
    signedInAs(signInAs);
    return true;
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    final hold = holdSignOut;
    if (hold != null) await hold.future;
    final failure = signOutFailure;
    if (failure != null) throw failure;
    signedInAs(null);
  }

  void signedInAs(String? id) {
    userId = id;
    _changes.add(id);
  }

  /// Pushes a session event without touching [userId], the way a stale event
  /// reaches the controller after a newer session exists.
  void emitUserIdChange(String? id) => _changes.add(id);

  /// Pushes an error through the auth stream, the way a retryable token
  /// refresh failure reaches the subscriber.
  void emitError(Object error) => _changes.addError(error);
}
