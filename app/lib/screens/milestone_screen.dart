import 'package:material_ui/material_ui.dart';

import '../domain/album.dart';
import '../ui/editorial_theme.dart';
import '../ui/strings.dart';
import '../ui/widgets/milestone_card.dart';

/// One achieved milestone as a full page. Plan 2 adds Share.
class MilestoneScreen extends StatelessWidget {
  const MilestoneScreen({super.key, required this.code, required this.album});

  final String code;
  final Album album;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Palette.canvas,
      appBar: AppBar(title: const Text(S.milestones)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: Center(
                child: MilestoneCard(code: code, album: album),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
