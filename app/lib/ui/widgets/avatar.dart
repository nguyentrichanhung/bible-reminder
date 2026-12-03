import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../editorial_theme.dart';
import '../strings.dart';

/// One of the eight Community pictures: a tinted circle with a flat motif at
/// 55% of its size.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.index, this.size = 40});

  static const count = 8;

  static const _looks = <({Color background, Color ink, String motif})>[
    (
      background: Color(0xffdceeb1),
      ink: Palette.ink,
      motif: 'assets/avatars/leaf.svg',
    ),
    (
      background: Color(0xffc5b0f4),
      ink: Palette.ink,
      motif: 'assets/avatars/wave.svg',
    ),
    (
      background: Color(0xfff4ecd6),
      ink: Palette.ink,
      motif: 'assets/avatars/lamp.svg',
    ),
    (
      background: Color(0xffefd4d4),
      ink: Palette.ink,
      motif: 'assets/avatars/sun.svg',
    ),
    (
      background: Color(0xffc8e6cd),
      ink: Palette.ink,
      motif: 'assets/avatars/tree.svg',
    ),
    (
      background: Color(0xfff3c9b6),
      ink: Palette.ink,
      motif: 'assets/avatars/drop.svg',
    ),
    (
      background: Color(0xff1f1d3d),
      ink: Colors.white,
      motif: 'assets/avatars/grape.svg',
    ),
    (
      background: Color(0xffe4ebd9),
      ink: Palette.ink,
      motif: 'assets/avatars/bird.svg',
    ),
  ];

  final int index;
  final double size;

  @override
  Widget build(BuildContext context) {
    final look = _looks[index % count];
    return Semantics(
      label: S.avatarLabel(index),
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: look.background,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: SvgPicture.asset(
              look.motif,
              width: size * 0.55,
              height: size * 0.55,
              colorFilter: ColorFilter.mode(look.ink, BlendMode.srcIn),
            ),
          ),
        ),
      ),
    );
  }
}
