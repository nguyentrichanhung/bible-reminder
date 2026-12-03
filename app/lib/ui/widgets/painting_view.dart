import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/album.dart';
import '../editorial_theme.dart';
import '../strings.dart';

/// A painting split into three vertical pieces. Pieces that are still locked
/// are covered by paper-coloured thirds, so a painting opens one third at a
/// time.
class PaintingView extends StatelessWidget {
  const PaintingView({
    super.key,
    required this.state,
    this.radius = BorderRadius.zero,
  });

  final PictureState state;
  final BorderRadius radius;

  static const _thirds = 3;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: S.paintingProgress(state.picture.title, state.revealedCount),
      child: ClipRRect(
        borderRadius: radius,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Stack(
              fit: StackFit.expand,
              children: [
                SvgPicture.asset(state.picture.asset, fit: BoxFit.cover),
                for (var i = 0; i < _thirds; i++)
                  if (!state.revealedPieces.contains(i))
                    Positioned(
                      key: ValueKey('locked-$i'),
                      left: width * i / _thirds,
                      width: width / _thirds,
                      top: 0,
                      bottom: 0,
                      child: const ColoredBox(color: Palette.locked),
                    ),
                if (!state.complete)
                  for (var i = 1; i < _thirds; i++)
                    Positioned(
                      key: ValueKey('divider-$i'),
                      left: width * i / _thirds - 0.75,
                      width: 1.5,
                      top: 0,
                      bottom: 0,
                      child: const ColoredBox(color: Palette.canvas),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}
