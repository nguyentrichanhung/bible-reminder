import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../community/community_api.dart';
import '../community/community_auth.dart';
import '../community/community_controller.dart';
import '../domain/milestones.dart';
import '../ui/editorial_theme.dart';
import '../ui/format.dart';
import '../ui/strings.dart';
import '../ui/widgets/avatar.dart';
import '../ui/widgets/milestone_card.dart';
import 'community_gate.dart';

/// How far from the end of the feed the next page starts loading.
const _loadMoreDistance = 600.0;

final _muted = TypeStyles.body.copyWith(color: Palette.muted);
final _strong = TypeStyles.weighted(TypeStyles.body, FontWeight.w500);
final _minePillLabel = _strong.copyWith(color: Colors.white);
final _tile = BoxDecoration(
  color: Palette.tile,
  borderRadius: BorderRadius.circular(8),
  border: Border.all(color: Palette.hairline),
);

enum _PostAction { delete, hidePost, hidePerson }

/// The public Community feed: everyone's milestones, the join tile, reactions,
/// hides and paging.
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, required this.controller});

  final CommunityController controller;

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final _scroll = ScrollController();

  /// True while the feed is already inside the distance that loads the next
  /// page, so one approach to the end loads one page.
  bool _atEnd = false;

  /// True after a failed page: the next approach to the end may retry, but the
  /// screen never retries on its own.
  bool _paused = false;

  bool _joining = false;

  /// The feed the latches were last evaluated against.
  int _posts = 0;
  CommunityState _state = CommunityState.loading;

  CommunityController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _posts = _controller.posts.length;
    _state = _controller.state;
    _controller.addListener(_changed);
    _fillAfterFrame();
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final posts = _controller.posts.length;
    final state = _controller.state;
    if (posts != _posts || state != _state) {
      _paused = false;
      _atEnd = false;
      _posts = posts;
      _state = state;
    }
    setState(() {});
    _fillAfterFrame();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: SingleChildScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(24),
            child: _feed(),
          ),
        ),
      ),
    );
  }

  Widget _feed() {
    final state = _controller.state;
    final posts = <(FeedPost, MilestoneKind)>[];
    for (final post in _controller.posts) {
      // A newer app can post a code this build has no card for.
      if (!isKnownCode(post.code)) continue;
      posts.add((post, kindOf(post.code)));
    }
    final loaded =
        state != CommunityState.loading &&
        state != CommunityState.unavailable &&
        state != CommunityState.unconfigured;
    final shown = loaded ? posts : const <(FeedPost, MilestoneKind)>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.tabs[3], style: TypeStyles.title),
        const SizedBox(height: 16),
        if (state == CommunityState.signedOut) _joinTile(),
        if (state == CommunityState.unavailable ||
            state == CommunityState.unconfigured)
          Text(S.communityUnavailable, style: _muted),
        for (final (post, kind) in shown)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _postTile(post, kind),
          ),
        // An empty page is not the end of the feed: the next one may still
        // hold rows this build can show (R32).
        if (shown.isEmpty && loaded && !_controller.hasMore)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(S.noPosts, style: _muted),
          ),
        if (_controller.loadingMore)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }

  Widget _joinTile() => Container(
    padding: const EdgeInsets.all(16),
    decoration: _tile,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.joinTitle, style: _strong),
        const SizedBox(height: 4),
        Text(S.joinBody, style: TypeStyles.body),
        for (final provider in _controller.providers) ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _joining ? null : () => _join(provider),
            child: Text(
              provider == SignInProvider.apple
                  ? S.continueApple
                  : S.continueGoogle,
            ),
          ),
        ],
      ],
    ),
  );

  Widget _postTile(FeedPost post, MilestoneKind kind) => Container(
    padding: const EdgeInsets.all(16),
    decoration: _tile,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Avatar(index: post.authorAvatar, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(post.authorName, style: _strong),
                  Text(
                    '${kindLabel(kind)} · '
                    '${relativeTime(post.createdAt, DateTime.now())}',
                    style: TypeStyles.meta,
                  ),
                ],
              ),
            ),
            // Only a member can hide anything; a guest gets a join tile
            // instead of a menu that cannot work (R33).
            if (_controller.state == CommunityState.member) _menu(post),
          ],
        ),
        const SizedBox(height: 12),
        MilestoneCard(code: post.code),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (index, label) in S.reactions.indexed)
              _reaction(post, Reaction.values[index], label),
          ],
        ),
      ],
    ),
  );

  Widget _menu(FeedPost post) => SizedBox.square(
    dimension: 48,
    child: PopupMenuButton<_PostAction>(
      icon: const Icon(Icons.more_horiz),
      padding: EdgeInsets.zero,
      onSelected: (action) => _onMenu(post, action),
      itemBuilder: (context) => [
        if (post.isMine)
          const PopupMenuItem(
            value: _PostAction.delete,
            child: Text(S.deletePost),
          )
        else ...[
          const PopupMenuItem(
            value: _PostAction.hidePost,
            child: Text(S.hidePost),
          ),
          PopupMenuItem(
            value: _PostAction.hidePerson,
            child: Text(S.hidePerson(post.authorName)),
          ),
        ],
      ],
    ),
  );

  Widget _reaction(FeedPost post, Reaction kind, String label) {
    final mine = post.mine == kind;
    final text = S.reactionCount(label, post.counts[kind] ?? 0);
    return Semantics(
      button: true,
      selected: mine,
      label: text,
      onTap: () => _react(post, kind),
      child: ExcludeSemantics(
        child: SizedBox(
          height: 48,
          child: Material(
            color: mine ? Palette.ink : Palette.tile,
            clipBehavior: Clip.antiAlias,
            shape: StadiumBorder(
              side: BorderSide(color: mine ? Palette.ink : Palette.hairline),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => _react(post, kind),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: Text(text, style: mine ? _minePillLabel : _strong),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Signs in with [provider] and creates the profile on the way. The pills
  /// stay disabled until it ends, so one tap starts one sign-in.
  Future<void> _join(SignInProvider provider) async {
    if (_joining) return;
    setState(() => _joining = true);
    try {
      await ensureMember(context, _controller, provider: provider);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _react(FeedPost post, Reaction kind) async {
    // A tap that joins Community reacts to nothing: the person taps again
    // (R29).
    final member = _controller.state == CommunityState.member;
    if (!await ensureMember(context, _controller)) return;
    if (!mounted || !member) return;
    await _act(() => _controller.react(post.id, kind));
  }

  Future<void> _onMenu(FeedPost post, _PostAction action) async {
    switch (action) {
      case _PostAction.delete:
        // The confirmation is for the account that opened it.
        final account = _controller.generation;
        if (await _confirmDelete() &&
            mounted &&
            _controller.generation == account) {
          await _act(() => _controller.deletePost(post.id));
        }
      case _PostAction.hidePost:
        await _act(() => _controller.hidePost(post.id));
      case _PostAction.hidePerson:
        await _act(() => _controller.hidePerson(post.authorId));
    }
  }

  Future<bool> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: const Text(S.deletePostConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(S.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(S.delete),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  /// Runs one Community action and reports a failure the session did not
  /// cause; a lost session switches the screen to the join tile instead.
  Future<void> _act(
    Future<void> Function() action, {
    VoidCallback? onFailure,
  }) async {
    try {
      await action();
    } on CommunityException catch (error) {
      if (!mounted) return;
      onFailure?.call();
      if (error.failure == CommunityFailure.signedOut) return;
      _report(S.cantReach);
    }
  }

  void _report(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _loadMore() =>
      _act(_controller.loadMore, onFailure: () => _paused = true);

  Future<void> _refresh() async {
    _paused = false;
    _atEnd = false;
    await _controller.refresh();
  }

  /// A page can be shorter than the viewport, or render nothing at all when
  /// every post in it has an unknown code, so after each feed change the
  /// screen checks once whether another page is still needed.
  void _fillAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _paused || !_controller.hasMore) return;
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent - _loadMoreDistance) {
        unawaited(_loadMore());
      }
    });
  }

  bool _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (!metrics.hasContentDimensions) return false;
    final near = metrics.pixels >= metrics.maxScrollExtent - _loadMoreDistance;
    if (!near) {
      // Leaving the end lets a failed page be tried again.
      _paused = false;
    } else if (!_atEnd && !_paused) {
      unawaited(_loadMore());
    }
    _atEnd = near;
    return false;
  }
}
