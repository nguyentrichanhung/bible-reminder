import 'package:material_ui/material_ui.dart';

import '../app/app_controller.dart';
import '../community/community_controller.dart';
import '../domain/album.dart';
import '../domain/milestones.dart';
import '../ui/editorial_theme.dart';
import '../ui/format.dart';
import '../ui/strings.dart';
import '../ui/widgets/painting_view.dart';
import '../ui/widgets/share_pill.dart';
import 'community_gate.dart';
import 'milestone_screen.dart';
import 'painting_screen.dart';

const _thumbShape = BorderRadius.all(Radius.circular(8));

final _setTitle = TypeStyles.label.copyWith(color: Palette.muted);

/// The reward collection: every painting by set, then the milestones reached.
class AlbumScreen extends StatefulWidget {
  const AlbumScreen({
    super.key,
    required this.controller,
    required this.community,
  });

  final AppController controller;
  final CommunityController community;

  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  /// Shares in flight, keyed by account and code, so their pill stays disabled
  /// until it ends and an old account's share never holds the next one's.
  final _sharing = <String>{};

  String _key(String code) => '${widget.community.generation}/$code';

  @override
  void initState() {
    super.initState();
    widget.community.addListener(_changed);
  }

  @override
  void dispose() {
    widget.community.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _share(String code) async {
    final key = _key(code);
    if (!_sharing.add(key)) return;
    setState(() {});
    try {
      await shareMilestone(context, widget.community, code);
    } finally {
      _sharing.remove(key);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final album = controller.album;
    if (album == null) {
      return Center(child: Text(S.cantOpenData, style: TypeStyles.label));
    }
    final milestones = [...controller.milestones]
      ..sort((a, b) => b.achievedAt.compareTo(a.achievedAt));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(S.tabs[2], style: TypeStyles.title),
            const SizedBox(height: 4),
            Text(
              controller.isAndroid
                  ? S.albumSummary(
                      album.completedCount,
                      formatDuration(album.totalSeconds),
                    )
                  : S.reportOnly,
              style: TypeStyles.meta,
            ),
            if (album.completedCount == album.pictures.length) ...[
              const SizedBox(height: 8),
              Text(S.allComplete, style: _setTitle),
            ],
            for (final set in paintingSets) ...[
              const SizedBox(height: 24),
              Text(set.title, style: _setTitle),
              for (final picture in set.pictures)
                _PaintingRow(
                  state: album.pictures.firstWhere(
                    (state) => state.picture.id == picture.id,
                  ),
                  album: album,
                ),
            ],
            if (milestones.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(S.milestones, style: _setTitle),
              for (final milestone in milestones)
                _MilestoneRow(
                  milestone: milestone,
                  album: album,
                  community: widget.community,
                  sharing: _sharing.contains(_key(milestone.code)),
                  onShare: () => _share(milestone.code),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaintingRow extends StatelessWidget {
  const _PaintingRow({required this.state, required this.album});

  final PictureState state;
  final Album album;

  @override
  Widget build(BuildContext context) {
    final picture = state.picture;
    final toNext = album.minutesToNextPiece;
    final fact = state.complete
        ? picture.reference
        : album.current?.picture.id == picture.id && toNext != null
        ? S.toGo(formatDuration(toNext * 60))
        : S.locked;
    void open() => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PaintingScreen(state: state, album: album),
      ),
    );
    // The row announces itself as one button: progress, then the visible fact.
    return Semantics(
      button: true,
      label: '${S.paintingProgress(picture.title, state.revealedCount)}, $fact',
      onTap: open,
      excludeSemantics: true,
      child: InkWell(
        onTap: open,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Palette.hairline)),
          ),
          child: Row(
            children: [
              _Thumb(state: state),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(picture.title, style: TypeStyles.body),
                    const SizedBox(height: 4),
                    _Dots(state: state),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Text(
                  fact,
                  style: TypeStyles.meta,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A fully locked painting is a blank tile rather than its art, and it carries
/// the same progress label the art would.
class _Thumb extends StatelessWidget {
  const _Thumb({required this.state});

  final PictureState state;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      height: 56,
      child: state.revealedCount == 0
          ? Semantics(
              label: S.paintingProgress(state.picture.title, 0),
              child: const ClipRRect(
                borderRadius: _thumbShape,
                child: ColoredBox(
                  color: Palette.locked,
                  child: SizedBox.expand(),
                ),
              ),
            )
          : PaintingView(state: state, radius: _thumbShape),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.state});

  final PictureState state;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 4,
      children: [
        for (var i = 0; i < state.picture.thresholds.length; i++)
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: state.revealedPieces.contains(i)
                  ? Palette.ribbon
                  : Palette.ink.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
          ),
      ],
    );
  }
}

class _MilestoneRow extends StatelessWidget {
  const _MilestoneRow({
    required this.milestone,
    required this.album,
    required this.community,
    required this.sharing,
    required this.onShare,
  });

  final Milestone milestone;
  final Album album;
  final CommunityController community;
  final bool sharing;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final configured = community.state != CommunityState.unconfigured;
    final posted = community.postedCodes.contains(milestone.code);
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MilestoneScreen(
            code: milestone.code,
            album: album,
            community: community,
          ),
        ),
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Palette.hairline)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                milestoneLabel(milestone.code),
                style: TypeStyles.body,
              ),
            ),
            const SizedBox(width: 12),
            Text(monthDay(milestone.achievedAt), style: TypeStyles.meta),
            if (configured) ...[
              const SizedBox(width: 12),
              if (posted)
                Text(S.shared, style: TypeStyles.meta)
              else
                SharePill(label: S.share, onTap: sharing ? null : onShare),
            ],
          ],
        ),
      ),
    );
  }
}
