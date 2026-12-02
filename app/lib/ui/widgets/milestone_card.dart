import 'package:material_ui/material_ui.dart';

import '../../domain/album.dart';
import '../../domain/milestones.dart';
import '../editorial_theme.dart';
import '../strings.dart';
import 'painting_view.dart';

const _titleStyle = TextStyle(
  fontFamily: 'Newsreader',
  fontSize: 22,
  fontWeight: FontWeight.w400,
  fontVariations: [FontVariation('wght', 400)],
);

const _countStyle = TextStyle(
  fontFamily: 'Newsreader',
  fontSize: 48,
  fontWeight: FontWeight.w400,
  fontVariations: [FontVariation('wght', 400)],
);

const _paintingRadius = BorderRadius.all(Radius.circular(4));

/// The share-card template for one achieved milestone.
class MilestoneCard extends StatelessWidget {
  const MilestoneCard({super.key, required this.code, this.album});

  final String code;

  /// The viewer's album. A post from someone else has no album here, so it
  /// shows every piece complete.
  final Album? album;

  String get _value => code.substring(code.indexOf(':') + 1);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Palette.tile,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Palette.hairline),
      ),
      child: switch (kindOf(code)) {
        MilestoneKind.painting => _painting(),
        MilestoneKind.set => _set(),
        MilestoneKind.goalDays => _count(
          S.days(int.parse(_value)),
          S.ofGoalDays,
        ),
        MilestoneKind.hours => _count(S.hours(int.parse(_value)), S.ofReading),
      },
    );
  }

  Widget _painting() {
    final picture = albumPictures.firstWhere((picture) => picture.id == _value);
    return _column([
      _state(picture),
      const SizedBox(height: 12),
      Text(picture.title, style: _titleStyle),
      const SizedBox(height: 8),
      Text(picture.verse, style: TypeStyles.verse),
      const SizedBox(height: 8),
      Text(picture.reference, style: TypeStyles.meta),
    ]);
  }

  Widget _set() {
    final set = paintingSets.firstWhere((set) => set.id == _value);
    return _column([
      Row(
        spacing: 8,
        children: [
          for (final picture in set.pictures) Expanded(child: _state(picture)),
        ],
      ),
      const SizedBox(height: 12),
      Text(set.title, style: _titleStyle),
    ]);
  }

  Widget _count(String count, String caption) => _column([
    Text(count, style: _countStyle),
    Text(caption, style: TypeStyles.body),
  ]);

  Widget _state(AlbumPicture picture) => AspectRatio(
    aspectRatio: 1,
    child: PaintingView(
      state:
          album?.pictures.firstWhere(
            (state) => state.picture.id == picture.id,
          ) ??
          PictureState(picture, {
            for (var i = 0; i < picture.thresholds.length; i++) i,
          }, null),
      radius: _paintingRadius,
    ),
  );

  static Widget _column(List<Widget> children) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: children,
  );
}
