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

  Future<void> start() async {
    final api = _api;
    if (api == null) return;
    _session ??= _auth!.userIdChanges.listen(_onUserId);
    _state = CommunityState.loading;
    notifyListeners();
    try {
      final page = await api.feed(limit: _pageSize);
      _keep(page);
      await _loadAccount();
    } on CommunityException catch (error) {
      if (!await _lostSession(error)) _state = CommunityState.unavailable;
    }
    notifyListeners();
  }

  Future<void> refresh() async {
    final api = _api;
    if (api == null) return;
    try {
      _keep(await api.feed(limit: _pageSize));
      await _loadAccount();
    } on CommunityException catch (error) {
      if (!await _lostSession(error)) _state = CommunityState.unavailable;
    }
    notifyListeners();
  }

  Future<void> loadMore() async {
    final api = _api;
    if (api == null || !_hasMore || _loadingMore) return;
    _loadingMore = true;
    notifyListeners();
    try {
      final last = _posts.last;
      _keep(
        await api.feed(
          before: FeedCursor(createdAt: last.createdAt, id: last.id),
          limit: _pageSize,
        ),
        add: true,
      );
    } on CommunityException catch (error) {
      // The loaded pages stay; the next scroll tries again.
      await _lostSession(error);
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  Future<bool> signIn(SignInProvider provider) async {
    final api = _api;
    if (api == null) return false;
    if (!await _auth!.signIn(provider)) return false;
    try {
      await _loadAccount();
    } on CommunityException catch (error) {
      if (await _lostSession(error)) return false;
      rethrow;
    }
    notifyListeners();
    return true;
  }

  Future<void> saveProfile({required String name, required int avatar}) async {
    final api = _api;
    if (api == null || _savingProfile) return;
    _savingProfile = true;
    try {
      _profile = await api.setProfile(name: name, avatar: avatar);
      _state = CommunityState.member;
      notifyListeners();
    } on CommunityException catch (error) {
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
      final before = List<FeedPost>.of(_posts);
      final post = _posts[index];
      final next = post.mine == kind ? null : kind;
      _posts[index] = post.copyWith(
        counts: _countsAfter(post, next),
        mine: () => next,
      );
      notifyListeners();
      try {
        await api.react(postId, next);
      } on CommunityException catch (error) {
        _posts
          ..clear()
          ..addAll(before);
        notifyListeners();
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
      _postedCodes.add(code);
      notifyListeners();
    } on CommunityException catch (error) {
      if (error.failure == CommunityFailure.alreadyPosted) {
        _postedCodes.add(code);
        notifyListeners();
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
    await _auth!.signOut();
    _signedOut();
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    final api = _api;
    if (api == null || _deletingAccount) return;
    _deletingAccount = true;
    try {
      await api.deleteAccount();
      await _auth!.signOut();
      _signedOut();
      notifyListeners();
    } on CommunityException catch (error) {
      await _lostSession(error);
      rethrow;
    } finally {
      _deletingAccount = false;
    }
  }

  @override
  void dispose() {
    _session?.cancel();
    super.dispose();
  }

  /// An optimistic removal: the list changes first and comes back exactly as
  /// it was when the server refuses.
  Future<void> _remove(
    bool Function(FeedPost post) matches,
    Future<void> Function() call,
  ) async {
    if (_api == null) return;
    final before = List<FeedPost>.of(_posts);
    _posts.removeWhere(matches);
    notifyListeners();
    try {
      await call();
    } on CommunityException catch (error) {
      _posts
        ..clear()
        ..addAll(before);
      notifyListeners();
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

  /// Replaces the feed with [page], or appends it, and remembers whether the
  /// server has more.
  void _keep(List<FeedPost> page, {bool add = false}) {
    if (!add) _posts.clear();
    _posts.addAll(page);
    _hasMore = page.length == _pageSize;
  }

  Future<void> _loadAccount() async {
    if (_auth!.userId == null) {
      _signedOut();
      return;
    }
    final profile = await _api!.myProfile();
    _profile = profile;
    _postedCodes.clear();
    if (profile != null) _postedCodes.addAll(await _api.myPostCodes());
    _state = profile == null
        ? CommunityState.needsProfile
        : CommunityState.member;
  }

  void _signedOut() {
    _profile = null;
    _postedCodes.clear();
    _state = CommunityState.signedOut;
  }

  /// Ends the local session when the server says it is gone. The session API
  /// may already be gone too, which is not an error worth surfacing.
  Future<bool> _lostSession(CommunityException error) async {
    if (error.failure != CommunityFailure.signedOut) return false;
    try {
      await _auth!.signOut();
    } catch (_) {
      // The session is gone either way.
    }
    _signedOut();
    notifyListeners();
    return true;
  }

  Future<void> _onUserId(String? id) async {
    if (id == null) {
      _signedOut();
      notifyListeners();
      return;
    }
    try {
      await _loadAccount();
    } on CommunityException catch (error) {
      if (!await _lostSession(error)) _state = CommunityState.unavailable;
    }
    notifyListeners();
  }
}
