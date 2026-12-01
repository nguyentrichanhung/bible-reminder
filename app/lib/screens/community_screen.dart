import 'package:material_ui/material_ui.dart';

import '../ui/editorial_theme.dart';
import '../ui/strings.dart';

final _noPosts = TypeStyles.body.copyWith(color: Palette.muted);

class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Text(S.noPosts, textAlign: TextAlign.center, style: _noPosts),
  );
}
