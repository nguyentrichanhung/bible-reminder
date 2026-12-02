import 'package:material_ui/material_ui.dart';

import '../editorial_theme.dart';

/// A row of labels in a stadium track, the selected one a black pill. The
/// Journal periods and the admin post sort share it.
class SegmentedPill extends StatelessWidget {
  const SegmentedPill({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: ShapeDecoration(
      shape: const StadiumBorder(),
      color: Palette.ink.withValues(alpha: 0.06),
    ),
    child: Row(
      children: [
        for (final (index, label) in labels.indexed)
          Expanded(
            child: Semantics(
              button: true,
              selected: index == selected,
              child: InkWell(
                onTap: () => onSelected(index),
                customBorder: const StadiumBorder(),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: index == selected
                          ? Palette.ink
                          : Colors.transparent,
                    ),
                    child: Text(
                      label,
                      style:
                          TypeStyles.weighted(
                            TypeStyles.label,
                            index == selected
                                ? FontWeight.w500
                                : FontWeight.w400,
                          ).copyWith(
                            color: index == selected
                                ? Palette.tile
                                : Palette.ink,
                          ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
