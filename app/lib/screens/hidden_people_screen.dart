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

  /// The account this list was opened for (R26a), read before anything can
  /// change it.
  late final int _generation;

  /// The rows whose unhide is in flight, so each pill disables itself.
  final _unhiding = <String>{};

  @override
  void initState() {
    super.initState();
    _generation = widget.community.generation;
    widget.community.addListener(_checkIdentity);
    _load();
  }

  @override
  void dispose() {
    widget.community.removeListener(_checkIdentity);
    super.dispose();
  }

  /// One person's hidden list is not another's: a new identity closes the page
  /// rather than showing it (R26a).
  void _checkIdentity() {
    if (widget.community.generation != _generation) _close();
  }

  Future<void> _load() async {
    try {
      final people = await widget.community.hiddenPeople();
      if (!mounted || widget.community.generation != _generation) return;
      setState(() => _people = people);
    } on CommunityException catch (error) {
      if (!mounted) return;
      if (error.failure == CommunityFailure.signedOut) {
        // The session is gone, so Settings no longer shows its Community
        // section; going back is more honest than a reachability line.
        _close();
        return;
      }
      setState(() => _failed = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _report(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Goes back once when this list no longer belongs here: the session was
  /// revoked or another account took over. A second failing request must not
  /// pop the page behind this one.
  void _close() {
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
  }

  /// Removes the row only once the server took the unhide; a failure keeps it
  /// so the tap can be tried again.
  Future<void> _unhide(HiddenPerson person) async {
    if (!_unhiding.add(person.id)) return;
    setState(() {});
    try {
      await widget.community.unhidePerson(person.id);
    } on CommunityException catch (error) {
      if (!mounted) return;
      if (error.failure == CommunityFailure.signedOut) {
        _close();
      } else {
        _report(S.cantReach);
      }
      return;
    } catch (_) {
      _report(S.cantReach);
      return;
    } finally {
      if (mounted) setState(() => _unhiding.remove(person.id));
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
        SharePill(
          label: S.unhide,
          onTap: _unhiding.contains(person.id) ? null : () => _unhide(person),
        ),
      ],
    ),
  );
}
