import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_controller.dart';
import '../community/community_controller.dart';
import '../domain/album.dart';
import '../domain/milestones.dart';
import '../domain/usage.dart';
import '../ui/editorial_theme.dart';
import '../ui/format.dart';
import '../ui/strings.dart';
import '../ui/widgets/painting_view.dart';
import 'milestone_screen.dart';

const _tileShape = BorderRadius.all(Radius.circular(8));
const _tile = BoxDecoration(
  color: Palette.tile,
  borderRadius: _tileShape,
  border: Border.fromBorderSide(BorderSide(color: Palette.hairline)),
);

final _figureTail = TypeStyles.body.copyWith(
  fontSize: 18,
  color: Palette.muted,
);
final _mutedLabel = TypeStyles.label.copyWith(color: Palette.muted);
final _statValue = TypeStyles.figure.copyWith(fontSize: 22);

class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.controller,
    required this.community,
    required this.onEditGoal,
    required this.onSettings,
    required this.onChooseApp,
    required this.onOpenPainting,
  });

  final AppController controller;
  final CommunityController community;
  final VoidCallback onEditGoal;
  final VoidCallback onSettings;
  final VoidCallback onChooseApp;
  final VoidCallback onOpenPainting;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  bool _opening = false;

  /// Shows the newest unseen milestone first, then marks the rest seen, so a
  /// write that never finishes cannot consume a card the user has not seen.
  Future<void> _openMilestone(Milestone newest, Set<String> unseen) async {
    final album = widget.controller.album;
    if (_opening || album == null) return;
    setState(() => _opening = true);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MilestoneScreen(
          code: newest.code,
          album: album,
          community: widget.community,
        ),
      ),
    );
    try {
      // The pushed route is built on the frame after the push, so the card's
      // first frame is the second one; marking waits for it so a write can
      // never start before the card is on screen.
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      await widget.controller.markSeen(unseen);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(S.cantSave)));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _openUsageAccess() async {
    try {
      await const MethodChannel('vn.biblereminder/usage')
          .invokeMethod<void>('openUsageAccessSettings');
    } on PlatformException {
      _reportCantOpenSettings();
    } on MissingPluginException {
      _reportCantOpenSettings();
    }
  }

  void _reportCantOpenSettings() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(S.cantOpenSettings)));
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final goalMinutes = controller.goal?.minutes ?? 0;
    final album = controller.album;
    final unseen = [
      for (final milestone in controller.milestones)
        if (!milestone.seen) milestone,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(goalMinutes),
            const SizedBox(height: 16),
            _block(goalMinutes),
            if (album != null && unseen.isNotEmpty) ...[
              const SizedBox(height: 16),
              _notice(unseen.last, {
                for (final milestone in unseen) milestone.code,
              }, album),
            ],
            if (album != null) ...[
              const SizedBox(height: 16),
              _painting(album),
            ],
            const SizedBox(height: 24),
            _stats(),
          ],
        ),
      ),
    );
  }

  Widget _header(int goalMinutes) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: [
      Text(S.tabs[0], style: TypeStyles.title),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: _PillButton(
              label: S.goalPill(goalMinutes),
              onPressed: widget.onEditGoal,
            ),
          ),
          const SizedBox(width: 8),
          _GearButton(onPressed: widget.onSettings),
        ],
      ),
    ],
  );

  Widget _block(int goalMinutes) {
    final today = widget.controller.today;
    final measured = today?.status == UsageStatus.measured;
    final minutes = measured ? today!.seconds! ~/ 60 : null;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Palette.cream,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            longDate(widget.controller.anchor ?? DateTime.now()),
            style: TypeStyles.meta,
          ),
          if (minutes == null) ...[
            const SizedBox(height: 8),
            Text(
              _statusLine(today?.status, minutes, goalMinutes),
              style: TypeStyles.label,
            ),
            ..._statusAction(today?.status),
          ] else ...[
            const SizedBox(height: 12),
            // One paragraph so the goal tail keeps the figure's baseline and
            // drops to a second line by itself at large text sizes.
            Text.rich(
              key: const ValueKey('today-minutes'),
              TextSpan(
                children: [
                  TextSpan(text: '$minutes', style: TypeStyles.display),
                  TextSpan(
                    text: ' ${S.perGoal(goalMinutes)}',
                    style: _figureTail,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: _fraction(today!, goalMinutes),
              minHeight: 6,
              color: Palette.ribbon,
              backgroundColor: Palette.ink.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.all(Radius.circular(3)),
            ),
            const SizedBox(height: 8),
            Text(
              _statusLine(today.status, minutes, goalMinutes),
              style: TypeStyles.label,
            ),
          ],
        ],
      ),
    );
  }

  double _fraction(UsageDay today, int goalMinutes) => goalMinutes == 0
      ? 0
      : (today.seconds! / (goalMinutes * 60)).clamp(0.0, 1.0);

  String _statusLine(UsageStatus? status, int? minutes, int goalMinutes) =>
      switch (status) {
        UsageStatus.measured when minutes! < goalMinutes => S.leftToday(
          goalMinutes - minutes,
        ),
        UsageStatus.measured when minutes == goalMinutes => S.goalReached,
        UsageStatus.measured => S.overGoal(minutes! - goalMinutes),
        UsageStatus.permissionMissing => S.allowAccess,
        UsageStatus.unavailable => S.cantMeasure,
        UsageStatus.reportOnly => S.reportOnly,
        UsageStatus.readerMissing => S.readerMissing,
        UsageStatus.pending || null => S.notReady,
      };

  List<Widget> _statusAction(UsageStatus? status) => switch (status) {
    UsageStatus.permissionMissing => [
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _openUsageAccess,
        child: const Text(S.openSettings),
      ),
    ],
    UsageStatus.readerMissing => [
      const SizedBox(height: 16),
      FilledButton(
        onPressed: widget.onChooseApp,
        child: const Text(S.chooseApp),
      ),
    ],
    _ => const [],
  };

  Widget _notice(Milestone newest, Set<String> unseen, Album album) => InkWell(
    onTap: () => _openMilestone(newest, unseen),
    borderRadius: _tileShape,
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.all(16),
      decoration: _tile,
      child: Text(
        '${S.newMilestone} · ${milestoneLabel(newest.code)}',
        style: TypeStyles.body,
      ),
    ),
  );

  Widget _painting(Album album) {
    final current = album.current;
    return InkWell(
      onTap: widget.onOpenPainting,
      borderRadius: _tileShape,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.all(12),
        decoration: _tile,
        child: Row(
          children: [
            if (current != null) ...[
              SizedBox(
                width: 56,
                height: 56,
                child: PaintingView(
                  state: current,
                  radius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                current == null
                    ? S.allComplete
                    : S.pieceAway(
                        current.picture.title,
                        current.revealedCount + 1,
                        formatDuration(album.minutesToNextPiece! * 60),
                      ),
                style: TypeStyles.body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stats() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: _Stat(
          label: S.thisMonth,
          seconds: widget.controller.monthSeconds,
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: _Stat(label: S.thisYear, seconds: widget.controller.yearSeconds),
      ),
    ],
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.seconds});

  final String label;
  final int? seconds;

  @override
  Widget build(BuildContext context) {
    final value = seconds;
    return Container(
      padding: const EdgeInsets.only(top: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Palette.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _mutedLabel),
          const SizedBox(height: 4),
          Text(
            value == null ? S.noData : formatDuration(value),
            style: _statValue,
          ),
        ],
      ),
    );
  }
}

/// The goal chip opens the goal editor; the box keeps a 48dp tap target around
/// the smaller pill.
class _PillButton extends StatelessWidget {
  const _PillButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(24),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Palette.tile,
              border: Border.all(color: Palette.hairline),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Text(label, style: TypeStyles.label),
          ),
        ),
      ),
    );
  }
}

/// A 40px gear inside a 48dp tap target.
class _GearButton extends StatelessWidget {
  const _GearButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: S.settings,
      child: SizedBox(
        width: 48,
        height: 48,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Palette.tile,
                shape: BoxShape.circle,
                border: Border.all(color: Palette.hairline),
              ),
              child: const Icon(Icons.settings_outlined, size: 20),
            ),
          ),
        ),
      ),
    );
  }
}
