import 'package:material_ui/material_ui.dart';

import '../community/community_controller.dart';
import '../domain/album.dart';
import '../ui/editorial_theme.dart';
import '../ui/strings.dart';
import '../ui/widgets/milestone_card.dart';
import '../ui/widgets/share_pill.dart';
import 'community_gate.dart';

/// One achieved milestone as a full page, with its Share entry point.
class MilestoneScreen extends StatefulWidget {
  const MilestoneScreen({
    super.key,
    required this.code,
    required this.album,
    required this.community,
  });

  final String code;
  final Album album;
  final CommunityController community;

  @override
  State<MilestoneScreen> createState() => _MilestoneScreenState();
}

class _MilestoneScreenState extends State<MilestoneScreen> {
  /// The account whose share is in flight, so the pill stays disabled for that
  /// account only.
  int? _sharingFor;

  bool get _sharing => _sharingFor == widget.community.generation;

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

  Future<void> _share() async {
    if (_sharing) return;
    final account = widget.community.generation;
    setState(() => _sharingFor = account);
    try {
      await shareMilestone(context, widget.community, widget.code);
    } finally {
      if (mounted && _sharingFor == account) {
        setState(() => _sharingFor = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final community = widget.community;
    final posted = community.postedCodes.contains(widget.code);
    return Scaffold(
      backgroundColor: Palette.canvas,
      appBar: AppBar(),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MilestoneCard(code: widget.code, album: widget.album),
                    if (community.state != CommunityState.unconfigured) ...[
                      const SizedBox(height: 16),
                      SharePill(
                        label: posted ? S.shared : S.share,
                        filled: !posted,
                        onTap: posted || _sharing ? null : _share,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
