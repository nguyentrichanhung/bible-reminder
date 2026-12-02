import 'package:material_ui/material_ui.dart';

import '../community/community_api.dart';
import '../community/community_controller.dart';
import '../ui/editorial_theme.dart';
import '../ui/strings.dart';
import '../ui/widgets/avatar.dart';
import '../ui/widgets/share_pill.dart';

final _strong = TypeStyles.weighted(TypeStyles.body, FontWeight.w500);

const _tile = BoxDecoration(
  color: Palette.tile,
  borderRadius: BorderRadius.all(Radius.circular(8)),
  border: Border.fromBorderSide(BorderSide(color: Palette.hairline)),
);

/// The people this account hid, each with a way to bring their posts back.
class HiddenPeopleScreen extends StatefulWidget {
  const HiddenPeopleScreen({super.key, required this.community});

  final CommunityController community;

  @override
  State<HiddenPeopleScreen> createState() => _HiddenPeopleScreenState();
}

class _HiddenPeopleScreenState extends State<HiddenPeopleScreen> {
  List<HiddenPerson>? _people;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final people = await widget.community.hiddenPeople();
      if (mounted) setState(() => _people = people);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Removes the row only once the server took the unhide; a failure keeps it
  /// so the tap can be tried again.
  Future<void> _unhide(HiddenPerson person) async {
    try {
      await widget.community.unhidePerson(person.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(S.cantReach)));
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _people = [
        for (final row in _people ?? const <HiddenPerson>[])
          if (row.id != person.id) row,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    return Scaffold(
      backgroundColor: Palette.canvas,
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(S.hiddenPeople, style: TypeStyles.title),
              const SizedBox(height: 16),
              if (people == null && !_failed)
                const Center(child: CircularProgressIndicator())
              else if (_failed)
                Text(S.cantReach, style: TypeStyles.body)
              else if (people!.isEmpty)
                Text(S.noHiddenPeople, style: TypeStyles.body)
              else
                Container(
                  decoration: _tile,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (index, person) in people.indexed) ...[
                        if (index > 0)
                          const Divider(height: 1, color: Palette.rule),
                        _row(person),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(HiddenPerson person) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    child: Row(
      children: [
        Avatar(index: person.avatar, size: 32),
        const SizedBox(width: 12),
        Expanded(child: Text(person.name, style: _strong)),
        SharePill(label: S.unhide, onTap: () => _unhide(person)),
      ],
    ),
  );
}
