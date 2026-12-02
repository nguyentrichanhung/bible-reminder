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
final _pillLabel = TypeStyles.weighted(TypeStyles.body, FontWeight.w500);
final _minePillLabel = _pillLabel.copyWith(color: Colors.white);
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
  /// True while the feed is already inside the distance that loads the next
  /// page, so one approach to the end loads one page.
  bool _atEnd = false;

  CommunityController get _controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _controller.refresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(24),
            child: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => _feed(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _feed() {
    final state = _controller.state;
    final posts = <(FeedPost, MilestoneKind)>[];
    for (final post in _controller.posts) {
      final kind = _kindOf(post.code);
      // A newer app can post a kind this build does not know.
      if (kind != null) posts.add((post, kind));
    }
    final loaded =
        state != CommunityState.loading &&
        state != CommunityState.unavailable &&
        state != CommunityState.unconfigured;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.tabs[3], style: TypeStyles.title),
        const SizedBox(height: 16),
        if (state == CommunityState.signedOut) _joinTile(),
        if (state == CommunityState.unavailable ||
            state == CommunityState.unconfigured)
          Text(S.communityUnavailable, style: _muted),
        for (final (post, kind) in posts)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _postTile(post, kind),
          ),
        if (posts.isEmpty && loaded)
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
            onPressed: () => _join(provider),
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
                    '${_kindLabel(kind)} · '
                    '${relativeTime(post.createdAt, DateTime.now())}',
                    style: TypeStyles.meta,
                  ),
                ],
              ),
            ),
            _menu(post),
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
              side: BorderSide(
                color: mine ? Palette.ink : Palette.hairline,
              ),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => _react(post, kind),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: Text(text, style: mine ? _minePillLabel : _pillLabel),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _join(SignInProvider provider) async {
    await ensureMember(context, _controller, provider: provider);
  }

  Future<void> _react(FeedPost post, Reaction kind) async {
    if (!await ensureMember(context, _controller)) return;
    if (!mounted) return;
    await _act(() => _controller.react(post.id, kind));
  }

  Future<void> _onMenu(FeedPost post, _PostAction action) async {
    switch (action) {
      case _PostAction.delete:
        if (await _confirmDelete() && mounted) {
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
  Future<void> _act(Future<void> Function() action) async {
    try {
      await action();
    } on CommunityException catch (error) {
      if (!mounted || error.failure == CommunityFailure.signedOut) return;
      _report(S.cantReach);
    }
  }

  void _report(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  bool _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (!metrics.hasContentDimensions) return false;
    final near = metrics.pixels >= metrics.maxScrollExtent - _loadMoreDistance;
    if (near && !_atEnd) unawaited(_act(_controller.loadMore));
    _atEnd = near;
    return false;
  }
}

MilestoneKind? _kindOf(String code) {
  try {
    return kindOf(code);
  } on ArgumentError {
    return null;
  }
}

String _kindLabel(MilestoneKind kind) => switch (kind) {
  MilestoneKind.painting => S.kindPainting,
  MilestoneKind.set => S.kindSet,
  MilestoneKind.goalDays || MilestoneKind.hours => S.kindMilestone,
};
