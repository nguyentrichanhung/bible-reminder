import 'dart:async';

import 'package:flutter/foundation.dart';

import 'community_api.dart';
import 'community_auth.dart';

enum CommunityState {
  unconfigured,
  loading,
  unavailable,
  signedOut,
  needsProfile,
  member,
}

/// The Community feed and session as one observable state.
class CommunityController extends ChangeNotifier {
  CommunityController({required this._api, required this._auth});

  /// A build without server settings: the tab shows the unavailable line and
  /// every action does nothing.
  CommunityController.unconfigured() : _api = null, _auth = null {
    _state = CommunityState.unconfigured;
  }

  static const _pageSize = 20;

  final CommunityApi? _api;
  final CommunityAuth? _auth;

  CommunityState _state = CommunityState.loading;
  CommunityState get state => _state;

  Profile? _profile;
  Profile? get profile => _profile;

  final _posts = <FeedPost>[];
  List<FeedPost> get posts => List.unmodifiable(_posts);

  /// The last row of the last page, so paging survives posts leaving the feed.
  FeedCursor? _cursor;

  bool _hasMore = false;
  bool get hasMore => _hasMore;

  bool _loadingMore = false;
  bool get loadingMore => _loadingMore;

  final _postedCodes = <String>{};
  Set<String> get postedCodes => Set.unmodifiable(_postedCodes);

  List<SignInProvider> get providers => _auth?.providers ?? const [];

  StreamSubscription<String?>? _session;
  final _reacting = <String>{};
  final _sharing = <String>{};
  bool _savingProfile = false;
  bool _deletingAccount = false;
  bool _endingSession = false;
  bool _sessionSignedOut = false;
  bool _disposed = false;

  /// Bumped whenever the session changes, so a load already in flight cannot
  /// publish the previous account's profile.
  int _account = 0;

  /// Bumped whenever the feed reloads from the top, so a page that arrives
  /// late cannot land in a newer feed.
  int _feed = 0;

  Future<void> start() async {
    final api = _api;
    if (api == null) return;
    _session ??= _auth!.userIdChanges.listen(_onUserId);
    _state = CommunityState.loading;
    _notify();
    final feed = ++_feed;
    final account = _account;
    try {
      final page = await api.feed(limit: _pageSize);
      if (_gone(feed: feed)) return;
      _keep(page);
      await _loadAccount();
    } on CommunityException catch (error) {
      if (_gone(account: account)) return;
      if (!await _lostSession(error)) _state = CommunityState.unavailable;
    }
    _notify();
  }

  Future<void> refresh() async {
    final api = _api;
    if (api == null) return;
    final feed = ++_feed;
    final account = _account;
    try {
      final page = await api.feed(limit: _pageSize);
      if (_gone(feed: feed)) return;
      _keep(page);
      await _loadAccount();
    } on CommunityException catch (error) {
      if (_gone(account: account)) return;
      if (!await _lostSession(error)) _state = CommunityState.unavailable;
    }
    _notify();
  }

  Future<void> loadMore() async {
    final api = _api;
    final cursor = _cursor;
    if (api == null || cursor == null || !_hasMore || _loadingMore) return;
    _loadingMore = true;
    _notify();
    final feed = _feed;
    try {
      final page = await api.feed(before: cursor, limit: _pageSize);
      if (_gone(feed: feed)) return;
      _keep(page, add: true);
    } on CommunityException catch (error) {
      // The loaded pages and the state stay; the screen shows the failure.
      if (!_disposed && !await _lostSession(error)) rethrow;
    } finally {
      _loadingMore = false;
      _notify();
    }
  }

  Future<bool> signIn(SignInProvider provider) async {
    final api = _api;
    if (api == null) return false;
    final bool signedIn;
    try {
      signedIn = await _auth!.signIn(provider);
    } on CommunityException catch (error) {
      if (_disposed) return false;
      if (await _lostSession(error)) return false;
      rethrow;
    }
    if (!signedIn || _disposed) return false;
    _sessionSignedOut = false;
    final account = _account;
    try {
      await _loadAccount();
    } on CommunityException catch (error) {
      // A session that changed while the profile loaded keeps its own state.
      if (_gone(account: account)) return false;
      if (await _lostSession(error)) return false;
      rethrow;
    }
    _notify();
    return true;
  }

  Future<void> saveProfile({required String name, required int avatar}) async {
    final api = _api;
    if (api == null || _savingProfile) return;
    _savingProfile = true;
    try {
      final profile = await api.setProfile(name: name, avatar: avatar);
      if (_disposed) return;
      _profile = profile;
      _state = CommunityState.member;
      _notify();
    } on CommunityException catch (error) {
      if (_disposed) return;
      await _lostSession(error);
      rethrow;
    } finally {
      _savingProfile = false;
    }
  }

  Future<void> react(String postId, Reaction kind) async {
    final api = _api;
    if (api == null || !_reacting.add(postId)) return;
    try {
      final index = _posts.indexWhere((post) => post.id == postId);
      if (index < 0) return;
      final post = _posts[index];
      final next = post.mine == kind ? null : kind;
      _posts[index] = post.copyWith(
        counts: _countsAfter(post, next),
        mine: () => next,
      );
      _notify();
      try {
        await api.react(postId, next);
      } on CommunityException catch (error) {
        if (_disposed) return;
        _restoreReaction(post);
        _notify();
        await _lostSession(error);
        rethrow;
      }
    } finally {
      _reacting.remove(postId);
    }
  }

  Future<void> hidePost(String postId) =>
      _remove((post) => post.id == postId, () => _api!.hidePost(postId));

  Future<void> hidePerson(String userId) => _remove(
    (post) => post.authorId == userId,
    () => _api!.hidePerson(userId),
  );

  Future<void> deletePost(String postId) =>
      _remove((post) => post.id == postId, () => _api!.deletePost(postId));

  Future<void> share(String code) async {
    final api = _api;
    if (api == null || !_sharing.add(code)) return;
    try {
      await api.createPost(code);
      if (_disposed) return;
      _postedCodes.add(code);
      _notify();
    } on CommunityException catch (error) {
      if (_disposed) return;
      if (error.failure == CommunityFailure.alreadyPosted) {
        _postedCodes.add(code);
        _notify();
        return;
      }
      await _lostSession(error);
      rethrow;
    } finally {
      _sharing.remove(code);
    }
  }

  Future<void> signOut() async {
    if (_api == null) return;
    await _endSession();
  }

  Future<void> deleteAccount() async {
    final api = _api;
    if (api == null || _deletingAccount) return;
    _deletingAccount = true;
    try {
      await api.deleteAccount();
      if (_disposed) return;
      await _endSession();
    } on CommunityException catch (error) {
      if (_disposed) return;
      await _lostSession(error);
      rethrow;
    } finally {
      _deletingAccount = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _session?.cancel();
    super.dispose();
  }

  /// An optimistic removal: the list changes first, and only the posts this
  /// action took out come back when the server refuses.
  Future<void> _remove(
    bool Function(FeedPost post) matches,
    Future<void> Function() call,
  ) async {
    if (_api == null) return;
    final removed = [
      for (var i = 0; i < _posts.length; i++)
        if (matches(_posts[i])) (i, _posts[i]),
    ];
    _posts.removeWhere(matches);
    _notify();
    try {
      await call();
    } on CommunityException catch (error) {
      if (_disposed) return;
      _putBack(removed);
      _notify();
      await _lostSession(error);
      rethrow;
    }
  }

  Map<Reaction, int> _countsAfter(FeedPost post, Reaction? next) {
    final counts = Map<Reaction, int>.of(post.counts);
    final previous = post.mine;
    if (previous != null) counts[previous] = (counts[previous] ?? 0) - 1;
    if (next != null) counts[next] = (counts[next] ?? 0) + 1;
    return counts;
  }

  /// Puts back only the post this reaction changed, if it is still loaded.
  void _restoreReaction(FeedPost original) {
    final index = _posts.indexWhere((post) => post.id == original.id);
    if (index < 0) return;
    _posts[index] = _posts[index].copyWith(
      counts: original.counts,
      mine: () => original.mine,
    );
  }

  /// Puts [removed] back at their original spots, newest page first, skipping
  /// any post that came back another way.
  void _putBack(List<(int, FeedPost)> removed) {
    for (final (index, post) in removed) {
      if (_posts.any((loaded) => loaded.id == post.id)) continue;
      _posts.insert(index > _posts.length ? _posts.length : index, post);
    }
  }

  /// Replaces the feed with [page], or appends it, and remembers whether the
  /// server has more and where the next page starts.
  void _keep(List<FeedPost> page, {bool add = false}) {
    if (!add) {
      _posts.clear();
      _cursor = null;
    }
    _posts.addAll(page);
    _hasMore = page.length == _pageSize;
    if (page.isNotEmpty) {
      final last = page.last;
      _cursor = FeedCursor(createdAt: last.createdAt, id: last.id);
    }
  }

  /// Loads the profile and the codes into locals, then publishes them, the
  /// state and the codes together, but only while this is still the session
  /// the load started for.
  Future<void> _loadAccount() async {
    final account = _account;
    if (_auth!.userId == null) {
      _signedOut();
      return;
    }
    final profile = await _api!.myProfile();
    final codes = profile == null ? const <String>{} : await _api.myPostCodes();
    if (_gone(account: account)) return;
    _profile = profile;
    _postedCodes
      ..clear()
      ..addAll(codes);
    _state = profile == null
        ? CommunityState.needsProfile
        : CommunityState.member;
  }

  void _signedOut() {
    _account++;
    _profile = null;
    _postedCodes.clear();
    _state = CommunityState.signedOut;
  }

  /// The one path out of a session, used by the user, by a null auth event and
  /// by any signedOut failure. It always clears the account, so every loss
  /// leaves no data behind.
  ///
  /// [_endingSession] only stops a loss that lands while the sign-out below is
  /// still awaited; the null that sign-out emits is delivered after it returns,
  /// so [_sessionSignedOut] is what keeps that event from signing out again.
  /// Neither flag survives a new session, and a sign-out that throws leaves
  /// [_sessionSignedOut] false, so the next loss retries it.
  Future<void> _endSession() async {
    if (_endingSession) return;
    _endingSession = true;
    try {
      _signedOut();
      _notify();
      if (_sessionSignedOut) return;
      await _auth!.signOut();
      _sessionSignedOut = true;
    } catch (_) {
      // The local session is gone either way; the next loss retries.
    } finally {
      _endingSession = false;
    }
  }

  /// Ends the local session when the server says it is gone.
  Future<bool> _lostSession(CommunityException error) async {
    if (error.failure != CommunityFailure.signedOut) return false;
    await _endSession();
    return true;
  }

  Future<void> _onUserId(String? id) async {
    _account++;
    if (id == null) {
      await _endSession();
      return;
    }
    _sessionSignedOut = false;
    final account = _account;
    try {
      await _loadAccount();
    } on CommunityException catch (error) {
      if (_gone(account: account)) return;
      if (!await _lostSession(error)) _state = CommunityState.unavailable;
    }
    _notify();
  }

  /// True when a resumed await must do nothing: the controller is disposed or
  /// the session or feed it belongs to has moved on.
  bool _gone({int? account, int? feed}) =>
      _disposed ||
      (account != null && account != _account) ||
      (feed != null && feed != _feed);

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
