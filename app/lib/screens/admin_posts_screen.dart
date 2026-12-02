import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../community/community_api.dart';
import '../community/community_controller.dart';
import '../domain/milestones.dart';
import '../ui/editorial_theme.dart';
import '../ui/format.dart';
import '../ui/strings.dart';
import '../ui/widgets/segmented_pill.dart';

/// How far from the end of the list the next page starts loading.
const _loadMoreDistance = 600.0;
const _pageSize = 50;

final _muted = TypeStyles.body.copyWith(color: Palette.muted);
final _strong = TypeStyles.weighted(TypeStyles.body, FontWeight.w500);
const _tile = BoxDecoration(
  color: Palette.tile,
  borderRadius: BorderRadius.all(Radius.circular(8)),
  border: Border.fromBorderSide(BorderSide(color: Palette.hairline)),
);

enum _AdminAction { hide, delete, resetName, lockName }

/// Every post, with the admin's hide, delete and name tools.
class AdminPostsScreen extends StatefulWidget {
  const AdminPostsScreen({super.key, required this.community});

  final CommunityController community;

  @override
  State<AdminPostsScreen> createState() => _AdminPostsScreenState();
}

class _AdminPostsScreenState extends State<AdminPostsScreen> {
  final _scroll = ScrollController();

  AdminSort _sort = AdminSort.newest;
  List<AdminPost>? _rows;
  bool _failed = false;
  bool _hasMore = false;
  bool _loadingMore = false;

  /// Bumped on every reload from the top, so a page that arrives late from the
  /// previous sort cannot land in the new list.
  int _generation = 0;

  /// The server rows fetched for the current sort, and the rows deleted since.
  /// Their difference is where the next page starts, so a delete does not skip
  /// a row the server moved down.
  int _fetched = 0;
  int _deleted = 0;

  /// The post or author ids whose admin action is in flight, so the row's menu
  /// stays shut while it runs.
  final _busy = <String>{};

  /// The screen's server work, one piece at a time: a page never lands in a
  /// list a moderation action changed, and an action never runs against a page
  /// that is still on its way.
  Future<void> _chain = Future.value();

  /// Set once the screen is leaving, so a second failure cannot close the page
  /// behind it.
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<T> _serial<T>(Future<T> Function() work) {
    final result = _chain.then((_) => work());
    // A failed call still lets the queue move on; its own caller gets the
    // error.
    _chain = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _reload() {
    final generation = ++_generation;
    setState(() {
      _rows = null;
      _failed = false;
      _hasMore = false;
      _loadingMore = false;
      _fetched = 0;
      _deleted = 0;
    });
    return _serial(() async {
      // A page queued behind a failed one is dropped once this screen is
      // leaving with it (item 7).
      if (!mounted || _leaving || generation != _generation) return;
      final List<AdminPost> page;
      try {
        page = await widget.community.adminPosts(sort: _sort);
      } on CommunityException catch (error) {
        if (!mounted) return;
        // A revoked session closes the screen even when the page that reports
        // it is already obsolete (R22).
        if (_left(error)) return;
        if (generation != _generation) return;
        // The line stays on the page; the SnackBar says it too, the way every
        // other failure does.
        setState(() => _failed = true);
        _report(S.cantReach);
        return;
      } catch (_) {
        if (!mounted || generation != _generation) return;
        setState(() => _failed = true);
        _report(S.cantReach);
        return;
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _rows = page;
        _fetched = page.length;
        _hasMore = page.length == _pageSize;
      });
      _checkAfterFrame();
    });
  }

  Future<void> _loadMore() {
    if (_loadingMore || !_hasMore) return Future.value();
    final generation = _generation;
    setState(() => _loadingMore = true);
    return _serial(() async {
      if (!mounted || _leaving || generation != _generation) return;
      final List<AdminPost> page;
      try {
        // The offset is read here, after any delete already queued, so a
        // deleted row does not move the next page under it.
        page = await widget.community.adminPosts(
          sort: _sort,
          offset: _fetched - _deleted,
        );
      } on CommunityException catch (error) {
        if (!mounted) return;
        // A revoked session closes the screen even when the page that reports
        // it is already obsolete (R22).
        if (_left(error)) return;
        if (generation != _generation) return;
        setState(() => _loadingMore = false);
        _report(S.cantReach);
        return;
      } catch (_) {
        if (!mounted || generation != _generation) return;
        setState(() => _loadingMore = false);
        _report(S.cantReach);
        return;
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _rows = _append(_rows ?? const <AdminPost>[], page);
        _fetched += page.length;
        _hasMore = page.length == _pageSize;
        _loadingMore = false;
      });
      _checkAfterFrame();
    });
  }

  /// Appends [page], dropping a row the list already holds: a page asked for
  /// before a delete can repeat the row the delete then took out.
  List<AdminPost> _append(List<AdminPost> rows, List<AdminPost> page) {
    final loaded = {for (final row in rows) row.id};
    return [
      ...rows,
      for (final row in page)
        if (loaded.add(row.id)) row,
    ];
  }

  void _sortBy(int index) {
    final sort = AdminSort.values[index];
    if (sort == _sort) return;
    _sort = sort;
    unawaited(_reload());
  }

  /// Hides or unhides one post and updates its row in place. A post deleted in
  /// the meantime is a silent success on the server, so the row follows.
  Future<void> _hide(AdminPost post) => _run(post.id, () async {
    final hidden = !post.hiddenByAdmin;
    await widget.community.adminSetHidden(post.id, hidden);
    if (!mounted) return;
    setState(() {
      _rows = [
        for (final row in _rows ?? const <AdminPost>[])
          row.id == post.id ? row.copyWith(hiddenByAdmin: hidden) : row,
      ];
    });
  });

  Future<void> _delete(AdminPost post) async {
    if (!await _confirm(S.deletePostConfirm, S.delete)) return;
    if (!mounted) return;
    await _run(post.id, () async {
      await widget.community.adminDeletePost(post.id);
      if (!mounted) return;
      final rows = _rows ?? const <AdminPost>[];
      final kept = [
        for (final row in rows)
          if (row.id != post.id) row,
      ];
      // The next offset only moves back when this list still held the row: a
      // reload already replaced the list it came from.
      if (kept.length == rows.length) return;
      setState(() {
        _deleted++;
        _rows = kept;
      });
    });
  }

  Future<void> _resetName(AdminPost post, {required bool lock}) async {
    if (lock && !await _confirm(S.lockConfirm, S.lockName)) return;
    if (!mounted) return;
    await _run(post.authorId, () async {
      final name = await widget.community.adminResetName(
        post.authorId,
        lock: lock,
      );
      if (!mounted) return;
      setState(() {
        _rows = [
          for (final row in _rows ?? const <AdminPost>[])
            row.authorId == post.authorId
                ? row.copyWith(
                    authorName: name,
                    authorNameLocked: row.authorNameLocked || lock,
                  )
                : row,
        ];
      });
    });
  }

  /// Runs one admin action after the pages already queued, so a page lands
  /// first and the action reconciles against it. The row's menu waits.
  Future<void> _run(String id, Future<void> Function() action) async {
    if (!_busy.add(id)) return;
    setState(() {});
    try {
      // A queued action is dropped once the admin has left or been revoked.
      await _serial(() async {
        if (!mounted || _leaving) return;
        await action();
      });
    } on CommunityException catch (error) {
      if (!mounted) return;
      if (!_left(error)) _report(S.cantReach);
      return;
    } catch (_) {
      if (!mounted) return;
      _report(S.cantReach);
      return;
    } finally {
      if (mounted) {
        setState(() => _busy.remove(id));
        // A page the action made room for still fills the screen.
        _checkAfterFrame();
      }
    }
  }

  Future<bool> _confirm(String message, String confirm) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(S.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirm),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  void _report(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// True when the failure ends this screen: a signed-out call has already
  /// cleared the account, and a revoked admin can no longer use the list. It
  /// closes whatever sits above the screen (a confirmation, say) and then the
  /// screen itself.
  bool _left(CommunityException error) {
    if (error.failure != CommunityFailure.signedOut &&
        error.failure != CommunityFailure.notAllowed) {
      return false;
    }
    if (_leaving) return true;
    _leaving = true;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return true;
    Navigator.of(context).popUntil((page) => page == route);
    Navigator.of(context).pop();
    return true;
  }

  /// A page can be shorter than the viewport, so after each page the screen
  /// checks once whether another one is still needed.
  void _checkAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkEnd();
    });
  }

  void _checkEnd() {
    if (!_hasMore || _loadingMore || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - _loadMoreDistance) {
      unawaited(_loadMore());
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      backgroundColor: Palette.canvas,
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (_) {
            _checkEnd();
            return false;
          },
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(S.allPosts, style: TypeStyles.title),
                const SizedBox(height: 16),
                SegmentedPill(
                  labels: [S.newest, S.mostHidden],
                  selected: _sort.index,
                  onSelected: _sortBy,
                ),
                if (rows == null && !_failed)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_failed)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Text(S.cantReach, style: TypeStyles.body),
                  )
                else if (rows!.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Text(S.noPosts, style: _muted),
                  )
                else
                  for (final post in rows) _row(post),
                if (_loadingMore)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(AdminPost post) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: _tile,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_title(post), style: _strong),
                const SizedBox(height: 2),
                Text(_meta(post), style: TypeStyles.meta),
              ],
            ),
          ),
          SizedBox.square(
            dimension: 48,
            child: PopupMenuButton<_AdminAction>(
              icon: const Icon(Icons.more_horiz),
              padding: EdgeInsets.zero,
              // One action at a time for a post, and for an author's rename.
              enabled:
                  !_busy.contains(post.id) && !_busy.contains(post.authorId),
              onSelected: (action) => _onMenu(post, action),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: _AdminAction.hide,
                  child: Text(post.hiddenByAdmin ? S.unhide : S.hide),
                ),
                const PopupMenuItem(
                  value: _AdminAction.delete,
                  child: Text(S.delete),
                ),
                const PopupMenuItem(
                  value: _AdminAction.resetName,
                  child: Text(S.resetName),
                ),
                if (!post.authorNameLocked)
                  const PopupMenuItem(
                    value: _AdminAction.lockName,
                    child: Text(S.lockName),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  void _onMenu(AdminPost post, _AdminAction action) {
    switch (action) {
      case _AdminAction.hide:
        unawaited(_hide(post));
      case _AdminAction.delete:
        unawaited(_delete(post));
      case _AdminAction.resetName:
        unawaited(_resetName(post, lock: false));
      case _AdminAction.lockName:
        unawaited(_resetName(post, lock: true));
    }
  }

  /// A post from a newer build may carry a code this build cannot name, but
  /// the admin still needs its row to hide or delete it.
  String _title(AdminPost post) => isKnownCode(post.code)
      ? '${milestoneLabel(post.code)} · ${kindLabel(kindOf(post.code))}'
      : post.code;

  String _meta(AdminPost post) =>
      '${post.authorName} · '
      '${relativeTime(post.createdAt, DateTime.now())} · '
      '${S.hiddenBy(post.hiddenBy)} · '
      '${post.hiddenByAdmin ? S.hiddenState : S.visible}';
}
