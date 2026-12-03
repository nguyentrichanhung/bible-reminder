import 'dart:async';

import 'package:flutter/foundation.dart';

import 'community_api.dart';
import 'community_auth.dart';
import 'session_flag.dart';

enum CommunityState {
  unconfigured,
  loading,
  unavailable,
  signedOut,
  needsProfile,
  member,
}

/// Builds the real server access. Run at the first start, never at launch, so
/// a phone that never opens Community makes no network call (R24).
typedef CommunityOpener = Future<(CommunityApi, CommunityAuth)> Function();

/// The Community feed and session as one observable state.
class CommunityController extends ChangeNotifier {
  CommunityController({
    required this._api,
    required this._auth,
    SessionFlag? session,
  }) : _open = null,
       _sessionFlag = session ?? SessionFlag(value: _auth!.userId != null);

  /// A build without server settings: the tab shows the unavailable line and
  /// every action does nothing.
  CommunityController.unconfigured()
    : _open = null,
      _api = null,
      _auth = null,
      _sessionFlag = SessionFlag(value: false) {
    _state = CommunityState.unconfigured;
  }

  /// The real app: [open] runs at the first start (R24).
  CommunityController.lazy(CommunityOpener open, {required SessionFlag session})
    : _open = open,
      _api = null,
      _auth = null,
      _sessionFlag = session;

  static const _pageSize = 20;

  final CommunityOpener? _open;
  CommunityApi? _api;
  CommunityAuth? _auth;

  /// This phone's own record of a session, so Settings can answer without
  /// starting the SDK (R24).
  final SessionFlag _sessionFlag;

  CommunityState _state = CommunityState.loading;
  CommunityState get state => _state;

  /// True when the phone already holds a session. Local only: it reads the
  /// app's own flag, so opening Settings adds no network call and starts no
  /// SDK (R21, R24).
  bool get hasSession => _sessionFlag.value;

  Profile? _profile;
  Profile? get profile => _profile;

  final _posts = <FeedPost>[];

  /// The feed minus the rows a removal took out: [ _hidden ] for removals that
  /// finished and [_pendingRemoval] for those still on their way, so overlapping
  /// removals each keep only their own rows out (R28).
  List<FeedPost> get posts => List.unmodifiable([
    for (final post in _posts)
      if (!_hidden.contains(post.id) && !_pendingRemoval.containsKey(post.id))
        post,
  ]);

  final _hidden = <String>{};
  final _pendingRemoval = <String, int>{};

  /// The last row of the last page, so paging survives posts leaving the feed.
  FeedCursor? _cursor;

  bool _hasMore = false;
  bool get hasMore => _hasMore;

  bool _loadingMore = false;
  bool get loadingMore => _loadingMore;

  /// The first page load. Every caller joins it, so a screen that starts
  /// Community shares the load a tab already began.
  Future<void>? _startFuture;

  final _postedCodes = <String>{};
  Set<String> get postedCodes => Set.unmodifiable(_postedCodes);

  List<SignInProvider> get providers => _auth?.providers ?? const [];

  StreamSubscription<String?>? _session;

  /// The reactions and shares in flight, keyed by account and target, so an
  /// old account's held call neither blocks nor frees the next one's (R27a).
  final _reacting = <String>{};
  final _sharing = <String>{};

  /// The unhide in flight for each person, so a second tap waits for the same
  /// call instead of reporting a success that has not happened yet. Keyed by
  /// account like every hold here, so only its own account joins or frees it.
  final _unhiding = <String, Future<void>>{};

  /// The admin call in flight for each post, and for each member's rename, so
  /// a second tap joins the first instead of starting another.
  final _adminHidden = <String, Future<void>>{};
  final _adminDeleted = <String, Future<void>>{};
  final _adminReset = <String, Future<String>>{};

  /// The account generation whose profile save or account deletion is in
  /// flight; another account's tap is not blocked by it.
  int? _savingFor;
  int? _deletingFor;

  /// The feed generation whose first page is still loading. Paging waits for
  /// it, so a page never takes the cursor of a feed being replaced.
  int? _firstPageFor;
  bool _signingIn = false;
  bool _disposed = false;

  /// Bumped whenever the session changes, so a load or a session-loss report
  /// that started for an older session cannot touch the current one.
  int _account = 0;

  /// The identity token: it changes whenever the signed-in account does, so a
  /// screen can tell that the data it loaded belongs to someone else (R26a).
  int get generation => _account;

  /// Who a change is made for, read in the tick the action starts, before any
  /// await. The server refuses the change if the request reaches it under
  /// another session's token (p_as). A guest has no account, so the server
  /// answers not_signed_in.
  String get _caller => _auth?.userId ?? _noAccount;
  static const _noAccount = '00000000-0000-0000-0000-000000000000';

  /// The session the controller is already loading or showing. An auth event
  /// for it repeats what [signIn] or an earlier event started, so it must not
  /// supersede that load.
  String? _sessionUserId;

  /// Bumped whenever the feed reloads from the top, so a page that arrives
  /// late cannot land in a newer feed.
  int _feed = 0;

  /// The account generation a reload is running for, and that reload. A
  /// second trigger for the same identity joins it; a newer identity starts its
  /// own, and the older page dies with its generation (R26a).
  int? _reloading;
  Future<void>? _reloadFuture;

  /// The sign-out in flight. Every trigger joins it, so a burst of losses makes
  /// one call. It keeps its error for the user's own [signOut]; a loss ignores
  /// it and a later loss starts a fresh attempt (R12).
  Future<void>? _pendingSignOut;

  /// Loads the first page. Only the first call does anything: the tab starts
  /// Community the first time it opens, and [refresh] reloads it after that.
  /// The first start also opens the SDK.
  Future<void> start() => _startFuture ??= _start();

  /// Starts Community, or tries again after a start that ended unavailable, so
  /// an explicit Share tap recovers without opening the tab (R30). The retry is
  /// claimed in this tick, so overlapping callers share one attempt (R30a).
  Future<void> retryStart() {
    if (_state != CommunityState.unavailable) return start();
    return _startFuture = _start();
  }

  Future<void> _start() async {
    // Claim this attempt before the first await, so a second caller joins it
    // instead of starting another (R19, R30a).
    if (_state != CommunityState.unconfigured) {
      _state = CommunityState.loading;
    }
    _notify();
    if (!await _ensureOpen()) {
      if (_state != CommunityState.unconfigured) {
        _state = CommunityState.unavailable;
      }
      _notify();
      return;
    }
    final api = _api!;
    // The session the SDK reports first is the one this start loads, not an
    // identity change (R24).
    _sessionUserId ??= _auth!.userId;
    // A stream error is a failed refresh, not a sign-out: the session stands
    // and a real sign-out arrives as a null event (R25).
    _session ??= _auth!.userIdChanges.listen(_onUserId, onError: (Object _) {});
    final feed = _newFeed();
    final account = _account;
    final FeedPage page;
    try {
      page = await api.feed(limit: _pageSize);
    } catch (error) {
      _firstPageDone(feed);
      // A first page a newer feed replaced reports nothing, not even a
      // sign-out; the newer one settles the state.
      if (_gone(feed: feed)) return;
      if (error is CommunityException &&
          error.failure == CommunityFailure.signedOut) {
        await _lostSession(account, error);
      } else if (!_gone(feed: feed)) {
        _state = CommunityState.unavailable;
      }
      // A failed page never leaves the tab on the spinner, and an unexpected
      // error is still handled here so the memoized start always completes.
      if (_state == CommunityState.loading && !_gone(feed: feed)) {
        _state = CommunityState.unavailable;
      }
      _notify();
      return;
    }
    _firstPageDone(feed);
    if (_gone(feed: feed)) return;
    _keep(page);
    await _loadAccountOf(_account);
    _notify();
  }

  /// Opens the real server at the first start (R24). False when this build has
  /// no server settings or the SDK could not be opened.
  Future<bool> _ensureOpen() async {
    if (_api != null) return true;
    final open = _open;
    if (open == null) return false;
    try {
      final (api, auth) = await open();
      _api = api;
      _auth = auth;
    } catch (error) {
      debugPrint('Community is unavailable: $error');
      return false;
    }
    _reconcileFlag();
    return true;
  }

  /// Matches this phone's flag to the session the SDK restored, both ways
  /// (R24).
  void _reconcileFlag() {
    final signedIn = _auth!.userId;
    if ((signedIn != null) == _sessionFlag.value) return;
    if (signedIn == null) {
      // The flag outlived its session: the loss it stands for is the truth.
      _clearSession();
      _notify();
      return;
    }
    _markSignedIn();
  }

  /// Records that this phone holds a session, for the next launch (R24).
  void _markSignedIn() {
    if (!_sessionFlag.value) unawaited(_sessionFlag.write(true));
  }

  Future<void> refresh() async {
    final api = _api;
    if (api == null) return;
    final feed = _newFeed();
    final account = _account;
    final FeedPage page;
    try {
      page = await api.feed(limit: _pageSize);
    } on CommunityException catch (error) {
      _firstPageDone(feed);
      if (_gone(feed: feed)) return;
      if (error.failure == CommunityFailure.signedOut) {
        await _lostSession(account, error);
      } else if (!_gone(feed: feed)) {
        _state = CommunityState.unavailable;
      }
      // A failed page never leaves the tab on the spinner.
      if (_state == CommunityState.loading && !_gone(feed: feed)) {
        _state = CommunityState.unavailable;
      }
      _notify();
      return;
    }
    _firstPageDone(feed);
    if (_gone(feed: feed)) return;
    _keep(page);
    await _loadAccountOf(_account);
    _notify();
  }

  /// Reloads just the account, for a screen whose cached profile the server
  /// has changed (an admin reset and lock, for one). False when nothing was
  /// loaded: no session, a sign-out started, or the load failed. A failed
  /// load leaves the state as it was, so the caller can report it and retry.
  Future<bool> reloadProfile() async {
    if (_api == null || _pendingSignOut != null) return false;
    if (_state != CommunityState.member &&
        _state != CommunityState.needsProfile) {
      return false;
    }
    final account = _account;
    try {
      await _loadAccount();
    } on CommunityException catch (error) {
      if (_gone(account: account)) return false;
      // A lost session clears the state; any other failure is the caller's to
      // report.
      await _lostSession(account, error);
      return false;
    }
    if (_gone(account: account)) return false;
    _notify();
    return _state == CommunityState.member ||
        _state == CommunityState.needsProfile;
  }

  Future<void> loadMore() async {
    final api = _api;
    final cursor = _cursor;
    if (api == null || cursor == null || !_hasMore || _loadingMore) return;
    // A first page on its way replaces this cursor; paging waits for it.
    if (_firstPageFor == _feed) return;
    // An unavailable feed shows one line; paging resumes after a refresh.
    if (_state == CommunityState.unavailable) return;
    _loadingMore = true;
    _notify();
    final feed = _feed;
    final account = _account;
    try {
      final page = await api.feed(before: cursor, limit: _pageSize);
      if (_gone(feed: feed)) return;
      _keep(page, add: true);
    } on CommunityException catch (error) {
      // The loaded pages and the state stay; the screen shows the failure.
      // A page a newer feed replaced reports nothing, not even a sign-out.
      if (_gone(feed: feed)) return;
      if (await _lostSession(account, error)) return;
      rethrow;
    } finally {
      // Only the page that still owns the current feed may free its latch.
      if (!_gone(feed: feed)) {
        _loadingMore = false;
        _notify();
      }
    }
  }

  Future<bool> signIn(SignInProvider provider) async {
    final api = _api;
    if (api == null || _signingIn) return false;
    // Claim the sign-in before any await so a second tap can't slip past.
    _signingIn = true;
    String? published;
    try {
      final pending = _pendingSignOut;
      if (pending != null) {
        try {
          await pending;
        } catch (_) {
          // The sign-out belongs to the session being replaced (R12a: a failed
          // sign-out is only retried by the next loss trigger).
        }
      }
      if (_disposed) return false;
      published = await _signIn(provider);
    } finally {
      _signingIn = false;
      if (!_disposed) {
        // Whatever the sign-in did, settle the session auth actually holds.
        final current = _auth!.userId;
        if (published == null || current != published) {
          await _onUserId(current);
        }
      }
    }
    return published != null && published == _auth!.userId;
  }

  /// Signs in and loads the account. Returns the user id it published, or null
  /// when nothing was published.
  Future<String?> _signIn(SignInProvider provider) async {
    final attempt = _account;
    final before = _auth!.userId;
    final bool signedIn;
    try {
      signedIn = await _auth!.signIn(provider);
    } on CommunityException catch (error) {
      if (_disposed) return null;
      if (error.failure == CommunityFailure.signedOut) {
        await _lostSession(attempt, error);
        return null;
      }
      rethrow;
    }
    if (!signedIn || _disposed) return null;
    _markSignedIn();
    _sessionUserId = _auth!.userId;
    // Another person signs in from nothing, before the account load, and is
    // not a member until their own profile is in (R26a).
    if (_auth!.userId != before) {
      _beginIdentity();
      _state = CommunityState.loading;
      _notify();
    }
    final userId = _auth!.userId;
    final account = _account;
    try {
      await _loadAccount();
    } on CommunityException catch (error) {
      if (_disposed) return null;
      if (error.failure == CommunityFailure.signedOut) {
        await _lostSession(account, error);
        return null;
      }
      if (_gone(account: account)) return null;
      rethrow;
    }
    // A load that another session replaced proves nothing about this sign-in.
    if (_gone(account: account)) return null;
    if (_auth!.userId != userId) return null;
    if (_state != CommunityState.member &&
        _state != CommunityState.needsProfile) {
      return null;
    }
    await _reloadFeed();
    _notify();
    return userId;
  }

  /// Saves the name and picture. True only when the saved profile is now this
  /// account's: a save the account moved on from, or a second tap while one is
  /// in flight, reports false.
  Future<bool> saveProfile({required String name, required int avatar}) async {
    final api = _api;
    if (api == null) return false;
    final account = _account;
    if (_savingFor == account) return false;
    _savingFor = account;
    final user = _auth!.userId;
    final caller = _caller;
    try {
      final profile = await api.setProfile(caller, name: name, avatar: avatar);
      if (_gone(account: account, user: user)) return false;
      _profile = profile;
      _state = CommunityState.member;
      _notify();
      return true;
    } on CommunityException catch (error) {
      if (_disposed) return false;
      await _lostSession(account, error, user: user);
      if (_gone(account: account, user: user)) return false;
      rethrow;
    } finally {
      if (_savingFor == account) _savingFor = null;
    }
  }

  Future<void> react(String postId, Reaction kind) async {
    final api = _api;
    final account = _account;
    final key = '$account/$postId';
    if (api == null || !_reacting.add(key)) return;
    final user = _auth!.userId;
    final caller = _caller;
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
        await api.react(caller, postId, next);
      } on CommunityException catch (error) {
        if (_disposed) return;
        // Only the account that started the reaction puts its post back (R27).
        final lost = await _lostSession(account, error, user: user);
        if (!lost && !_gone(account: account, user: user)) {
          _restoreReaction(post);
          _notify();
        }
        rethrow;
      }
    } finally {
      _reacting.remove(key);
    }
  }

  Future<void> hidePost(String postId) => _remove(
    (post) => post.id == postId,
    (caller) => _api!.hidePost(caller, postId),
  );

  Future<void> hidePerson(String userId) => _remove(
    (post) => post.authorId == userId,
    (caller) => _api!.hidePerson(caller, userId),
  );

  /// The people this account hid. Straight through; the screen owns the list.
  /// A revoked session clears the account like the other actions do.
  Future<List<HiddenPerson>> hiddenPeople() async {
    final api = _api;
    if (api == null) return const <HiddenPerson>[];
    final account = _account;
    try {
      return await api.hiddenPeople();
    } on CommunityException catch (error) {
      if (_disposed) rethrow;
      await _lostSession(account, error);
      rethrow;
    }
  }

  /// Unhides one person and then reloads the feed so their posts return. A
  /// second call for the same person joins the call in flight.
  Future<void> unhidePerson(String userId) {
    final api = _api;
    if (api == null) return Future.value();
    final key = '$_account/$userId';
    final pending = _unhiding[key];
    if (pending != null) return pending;
    final future = _unhide(api, userId);
    _unhiding[key] = future;
    unawaited(
      future
          .whenComplete(() {
            if (identical(_unhiding[key], future)) _unhiding.remove(key);
          })
          .catchError((Object _) {}),
    );
    return future;
  }

  Future<void> _unhide(CommunityApi api, String userId) async {
    final account = _account;
    final user = _auth!.userId;
    final caller = _caller;
    try {
      await api.unhidePerson(caller, userId);
    } on CommunityException catch (error) {
      if (_disposed) rethrow;
      await _lostSession(account, error, user: user);
      rethrow;
    }
    // The feed now belongs to whoever is signed in; only this account's own
    // feed reloads to bring the person's posts back.
    if (_gone(account: account, user: user)) return;
    await refresh();
  }

  Future<void> deletePost(String postId) async {
    final index = _posts.indexWhere((post) => post.id == postId);
    final code = index < 0 ? null : _posts[index].code;
    final account = _account;
    final user = _auth?.userId;
    await _remove(
      (post) => post.id == postId,
      (caller) => _api!.deletePost(caller, postId),
    );
    // The server frees the code, so the milestone can be shared again (R31).
    if (code == null || _gone(account: account, user: user)) return;
    _postedCodes.remove(code);
    _notify();
  }

  Future<void> share(String code) async {
    final api = _api;
    final account = _account;
    final key = '$account/$code';
    if (api == null || !_sharing.add(key)) return;
    final user = _auth!.userId;
    final caller = _caller;
    try {
      await api.createPost(caller, code);
      if (_gone(account: account, user: user)) return;
      _postedCodes.add(code);
      _notify();
    } on CommunityException catch (error) {
      if (_disposed) return;
      if (error.failure == CommunityFailure.alreadyPosted) {
        if (_gone(account: account, user: user)) return;
        _postedCodes.add(code);
        _notify();
        return;
      }
      await _lostSession(account, error, user: user);
      rethrow;
    } finally {
      _sharing.remove(key);
    }
  }

  Future<void> signOut() async {
    if (_api == null) return;
    _clearSession();
    _notify();
    try {
      await _signOut();
    } finally {
      await _reloadFeed();
    }
  }

  Future<void> deleteAccount() async {
    final api = _api;
    if (api == null) return;
    final account = _account;
    if (_deletingFor == account) return;
    _deletingFor = account;
    final user = _auth!.userId;
    final caller = _caller;
    try {
      await api.deleteAccount(caller);
      if (_gone(account: account, user: user)) return;
      _clearSession();
      _notify();
      await _signOutQuietly();
      await _reloadFeed();
    } on CommunityException catch (error) {
      if (_disposed) return;
      await _lostSession(account, error, user: user);
      rethrow;
    } finally {
      if (_deletingFor == account) _deletingFor = null;
    }
  }

  /// One page of the admin list. Straight through: the screen owns the paging
  /// and its rows.
  Future<List<AdminPost>> adminPosts({
    required AdminSort sort,
    int offset = 0,
  }) {
    final api = _api;
    if (api == null) return Future.value(const <AdminPost>[]);
    return _adminCall((_) => api.adminPosts(sort: sort, offset: offset));
  }

  Future<void> adminSetHidden(String postId, bool hidden) {
    final api = _api;
    if (api == null) return Future.value();
    return _joined(
      _adminHidden,
      postId,
      (caller) => api.adminSetHidden(caller, postId, hidden),
    );
  }

  Future<void> adminDeletePost(String postId) {
    final api = _api;
    if (api == null) return Future.value();
    return _joined(
      _adminDeleted,
      postId,
      (caller) => api.adminDeletePost(caller, postId),
    );
  }

  /// Resets a member's name, locking it when [lock] is set, and returns the
  /// new name.
  Future<String> adminResetName(String userId, {required bool lock}) {
    final api = _api;
    if (api == null) {
      return Future.error(
        const CommunityException(CommunityFailure.unavailable),
      );
    }
    return _joined(
      _adminReset,
      userId,
      (caller) => api.adminResetName(caller, userId, lock: lock),
    );
  }

  /// Joins this account's admin call in flight for [target] and hands back its
  /// result, so a second tap follows one call.
  Future<T> _joined<T>(
    Map<String, Future<T>> inFlight,
    String target,
    Future<T> Function(String caller) call,
  ) {
    final key = '$_account/$target';
    final pending = inFlight[key];
    if (pending != null) return pending;
    final future = _adminCall(call);
    inFlight[key] = future;
    unawaited(
      future
          .whenComplete(() {
            if (identical(inFlight[key], future)) inFlight.remove(key);
          })
          .then((_) {}, onError: (Object _) {}),
    );
    return future;
  }

  /// Runs an admin call and reports a revoked session like every other action.
  /// A refused admin role is forgotten with it, so Settings stops offering the
  /// admin screen for an account that lost it.
  Future<T> _adminCall<T>(Future<T> Function(String caller) call) async {
    final account = _account;
    final user = _auth!.userId;
    try {
      return await call(_caller);
    } on CommunityException catch (error) {
      if (_disposed) rethrow;
      if (error.failure == CommunityFailure.notAllowed &&
          !_gone(account: account, user: user)) {
        _forgetAdmin();
      }
      await _lostSession(account, error, user: user);
      rethrow;
    }
  }

  /// Clears a cached admin role the server has just refused.
  void _forgetAdmin() {
    final profile = _profile;
    if (profile == null || !profile.isAdmin) return;
    _profile = Profile(
      id: profile.id,
      name: profile.name,
      avatar: profile.avatar,
      isAdmin: false,
      nameLocked: profile.nameLocked,
      nameChangedAt: profile.nameChangedAt,
    );
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _session?.cancel();
    super.dispose();
  }

  /// An optimistic removal: its rows leave the feed first, and only those come
  /// back when the server refuses (R28).
  Future<void> _remove(
    bool Function(FeedPost post) matches,
    Future<void> Function(String caller) call,
  ) async {
    if (_api == null) return;
    final account = _account;
    final user = _auth!.userId;
    final caller = _caller;
    final ids = [
      for (final post in _posts)
        if (matches(post)) post.id,
    ];
    for (final id in ids) {
      _pendingRemoval[id] = (_pendingRemoval[id] ?? 0) + 1;
    }
    _notify();
    try {
      await call(caller);
    } on CommunityException catch (error) {
      if (_disposed) return;
      final lost = await _lostSession(account, error, user: user);
      // Only the account that started the removal releases its hold or puts
      // its rows back (R27).
      if (!_gone(account: account, user: user)) {
        _release(ids);
        if (!lost) _notify();
      }
      rethrow;
    }
    if (_gone(account: account, user: user)) return;
    _hidden.addAll(ids);
    _release(ids);
  }

  /// Ends this removal's hold on [ids], leaving the rows [ _hidden ] took out.
  void _release(List<String> ids) {
    for (final id in ids) {
      final count = (_pendingRemoval[id] ?? 1) - 1;
      if (count > 0) {
        _pendingRemoval[id] = count;
      } else {
        _pendingRemoval.remove(id);
      }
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

  /// Replaces the feed with [page], or appends it, and remembers whether the
  /// server has more and where the next page starts. All of that follows the
  /// server page, so a page this build cannot show still moves it on (R32).
  void _keep(FeedPage page, {bool add = false}) {
    if (!add) {
      _posts.clear();
      _cursor = null;
      // The server leaves finished removals out of a fresh page, so only the
      // removals still on their way stay off it.
      _hidden.clear();
    }
    _posts.addAll(page.posts);
    _hasMore = page.rawCount == _pageSize;
    if (page.cursor != null) _cursor = page.cursor;
  }

  /// Loads the profile and the codes into locals, then publishes them, the
  /// state and the codes together, but only while this is still the session
  /// the load started for.
  Future<void> _loadAccount() async {
    final account = _account;
    final userId = _auth!.userId;
    if (userId == null) {
      // A guest reads the public feed and has no account to load.
      _profile = null;
      _postedCodes.clear();
      _state = CommunityState.signedOut;
      return;
    }
    final profile = await _api!.myProfile();
    if (_gone(account: account) || _auth!.userId != userId) return;
    final codes = profile == null
        ? const <String>{}
        : await _api!.myPostCodes();
    if (_gone(account: account) || _auth!.userId != userId) return;
    _profile = profile;
    _postedCodes
      ..clear()
      ..addAll(codes);
    _state = profile == null
        ? CommunityState.needsProfile
        : CommunityState.member;
    _markSignedIn();
  }

  /// Loads the account and reports a failure that still belongs to [account].
  Future<void> _loadAccountOf(int account) async {
    try {
      await _loadAccount();
    } on CommunityException catch (error) {
      if (error.failure == CommunityFailure.signedOut) {
        await _lostSession(account, error);
        return;
      }
      if (!_gone(account: account)) _state = CommunityState.unavailable;
    }
  }

  /// Clears the session locally. It never calls the auth API: a null event and
  /// a `signedOut` failure reach this the same way (R12).
  void _clearSession() {
    _beginIdentity();
    _sessionUserId = null;
    _state = CommunityState.signedOut;
    unawaited(_sessionFlag.write(false));
  }

  /// Starts over for a new identity: the rows, the paging, the holds and every
  /// per-account cache are gone in this tick, before any await (R26a).
  void _beginIdentity() {
    _account++;
    _profile = null;
    _postedCodes.clear();
    _unhiding.clear();
    _dropFeed();
  }

  /// Loads the first page for the current identity, once. A newer identity
  /// always starts its own reload; the older one publishes nothing (R26a).
  Future<void> _reloadFeed() {
    final account = _account;
    final pending = _reloadFuture;
    if (pending != null && _reloading == account) return pending;
    final future = _reload(account);
    _reloading = account;
    _reloadFuture = future;
    unawaited(
      future
          .whenComplete(() {
            if (!identical(_reloadFuture, future)) return;
            _reloading = null;
            _reloadFuture = null;
          })
          .then((_) {}, onError: (Object _) {}),
    );
    return future;
  }

  Future<void> _reload(int account) async {
    final api = _api;
    if (api == null || _startFuture == null) return;
    // The reload owns its first page: a refresh or a page already out for
    // this feed is superseded by it.
    final feed = _newFeed();
    try {
      final page = await api.feed(limit: _pageSize);
      _firstPageDone(feed);
      if (_gone(account: account, feed: feed)) return;
      _keep(page);
      _notify();
    } on CommunityException catch (error) {
      _firstPageDone(feed);
      // A reload a newer feed replaced reports nothing, not even a failure.
      if (_gone(account: account, feed: feed)) return;
      final lost = await _lostSession(account, error);
      // A member whose page failed sees cantReach; a session that is gone
      // keeps its join tile.
      if (!lost &&
          _auth!.userId != null &&
          !_gone(account: account, feed: feed)) {
        _state = CommunityState.unavailable;
        _notify();
      }
    }
  }

  /// Drops the rows, the cursor and any page still on its way.
  void _dropFeed() {
    _newFeed();
    _posts.clear();
    _hidden.clear();
    _pendingRemoval.clear();
    _cursor = null;
    _hasMore = false;
  }

  /// Takes over the feed. A page still out for the old feed can no longer free
  /// the paging latch, so the latch is freed here.
  int _newFeed() {
    _loadingMore = false;
    return _firstPageFor = ++_feed;
  }

  /// The first page of [feed] has settled, so paging may resume.
  void _firstPageDone(int feed) {
    if (_firstPageFor == feed) _firstPageFor = null;
  }

  /// The session-loss path for a `signedOut` failure: it only acts while the
  /// call still belongs to the current account, then starts the shared
  /// sign-out. Returns true when the error was a loss (stale ones included, so
  /// the caller stops without changing anything).
  Future<bool> _lostSession(
    int account,
    CommunityException error, {
    String? user,
  }) async {
    if (error.failure != CommunityFailure.signedOut) return false;
    if (_gone(account: account, user: user)) return true;
    // A call made without a session still signs out whatever the SDK holds
    // (R12a), but its reload would be refused the same way, so it stops here.
    final hadSession = _sessionUserId != null || _auth?.userId != null;
    _clearSession();
    _notify();
    await _signOutQuietly();
    if (hadSession) await _reloadFeed();
    return true;
  }

  /// The shared auth sign-out: the first trigger starts it, the rest join. The
  /// future keeps its error for [signOut]; every other caller ignores it.
  Future<void> _signOut() {
    final pending = _pendingSignOut;
    if (pending != null) return pending;
    final future = _auth!.signOut();
    _pendingSignOut = future;
    unawaited(
      future
          .whenComplete(() {
            if (identical(_pendingSignOut, future)) _pendingSignOut = null;
          })
          .catchError((Object _) {}),
    );
    return future;
  }

  Future<void> _signOutQuietly() async {
    try {
      await _signOut();
    } catch (_) {
      // A loss never reports a failing sign-out; the user's own does.
    }
  }

  Future<void> _onUserId(String? id) async {
    if (id == null) {
      // A null can land after a newer session is already current.
      if (_auth!.userId != null) return;
      // The SDK's first event for a guest is a null: nothing was lost (R24a).
      if (_sessionUserId == null && !_sessionFlag.value) return;
      _clearSession();
      _notify();
      await _reloadFeed();
      return;
    }
    // A sign-in in flight settles the session itself when it ends (R14).
    if (_signingIn) return;
    if (id == _sessionUserId) return;
    _sessionUserId = id;
    _markSignedIn();
    // The previous account's rows and caches are gone before the load, and
    // nothing member-only is offered until this account's own profile is in
    // (R26a).
    _beginIdentity();
    _state = CommunityState.loading;
    _notify();
    final account = _account;
    try {
      await _loadAccount();
    } on CommunityException catch (error) {
      if (error.failure == CommunityFailure.signedOut) {
        await _lostSession(account, error);
        return;
      }
      if (_gone(account: account)) return;
      _state = CommunityState.unavailable;
    }
    // A newer identity owns the feed now; this load must not reload it.
    if (_gone(account: account)) return;
    _notify();
    await _reloadFeed();
  }

  /// True when a resumed await must do nothing: the controller is disposed, or
  /// the session, the signed-in person or the feed it belongs to has moved on.
  bool _gone({int? account, int? feed, String? user}) =>
      _disposed ||
      (account != null && account != _account) ||
      (user != null && user != _auth?.userId) ||
      (feed != null && feed != _feed);

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
