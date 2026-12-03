import 'package:material_ui/material_ui.dart';

import '../domain/album.dart';
import '../ui/editorial_theme.dart';
import '../ui/format.dart';
import '../ui/strings.dart';
import '../ui/widgets/painting_view.dart';

final _paintingTitle = TypeStyles.title.copyWith(fontSize: 28);
final _mutedLabel = TypeStyles.label.copyWith(color: Palette.muted);

/// One painting as a full page: the art, its place in the set, then the verse
/// once it is complete. Plan 2 adds Share.
class PaintingScreen extends StatelessWidget {
  const PaintingScreen({super.key, required this.state, required this.album});

  final PictureState state;
  final Album album;

  @override
  Widget build(BuildContext context) {
    final set = setOf(state.picture);
    final isCurrent = album.current?.picture.id == state.picture.id;
    final toNext = album.minutesToNextPiece;
    return Scaffold(
      backgroundColor: Palette.canvas,
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: PaintingView(state: state),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      S.setPosition(
                        set.title,
                        set.pictures.indexOf(state.picture) + 1,
                      ),
                      style: TypeStyles.meta,
                    ),
                    const SizedBox(height: 8),
                    Text(state.picture.title, style: _paintingTitle),
                    const SizedBox(height: 12),
                    if (state.complete) ...[
                      Text(state.picture.verse, style: TypeStyles.verse),
                      const SizedBox(height: 8),
                      Text(state.picture.reference, style: TypeStyles.meta),
                      if (state.completedAt != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          S.completedOn(monthDay(state.completedAt!)),
                          style: _mutedLabel,
                        ),
                      ],
                    ] else
                      Text(
                        isCurrent && toNext != null
                            ? S.toNextPiece(formatDuration(toNext * 60))
                            : S.locked,
                        style: _mutedLabel,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
