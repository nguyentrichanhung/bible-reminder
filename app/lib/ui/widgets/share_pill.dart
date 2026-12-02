import 'package:material_ui/material_ui.dart';

import '../editorial_theme.dart';

final _filledLabel = TypeStyles.weighted(
  TypeStyles.body,
  FontWeight.w500,
).copyWith(color: Colors.white);
final _plainLabel = TypeStyles.weighted(TypeStyles.body, FontWeight.w500);

/// A Share or Shared pill. A filled one is black; a plain one is white. With
/// no [onTap] it reads as a disabled button.
class SharePill extends StatelessWidget {
  const SharePill({
    super.key,
    required this.label,
    this.onTap,
    this.filled = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      onTap: onTap,
      child: ExcludeSemantics(
        // A disabled pill must not pass its tap to a row behind it.
        child: AbsorbPointer(
          absorbing: onTap == null,
          child: SizedBox(
            height: 48,
            child: Material(
              color: filled ? Palette.ink : Palette.tile,
              clipBehavior: Clip.antiAlias,
              shape: StadiumBorder(
                side: BorderSide(
                  color: filled ? Palette.ink : Palette.hairline,
                ),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Center(
                    child: Text(
                      label,
                      style: filled ? _filledLabel : _plainLabel,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
