import 'package:material_ui/material_ui.dart';

import '../community/community_api.dart';
import '../community/community_controller.dart';
import '../ui/editorial_theme.dart';
import '../ui/format.dart';
import '../ui/strings.dart';
import '../ui/widgets/avatar.dart';
import 'community_bound.dart';

const _minName = 2, _maxName = 24;

/// Creates the Community profile, or edits the signed-in one.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.controller});

  final CommunityController controller;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with CommunityBound<ProfileScreen> {
  late final TextEditingController _name;
  late int _avatar;
  late bool _locked;

  /// True when the last reload of a locked profile failed, so its cached name
  /// cannot be trusted for a save.
  bool _needsReload = false;
  String? _error;
  bool _saving = false;

  bool get _editing => widget.controller.profile != null;

  /// The server's limit counts code points of the trimmed name, as does the
  /// counter.
  String get _trimmed => _name.text.trim();
  int get _count => _trimmed.runes.length;
  bool get _valid => _count >= _minName && _count <= _maxName;

  @override
  CommunityController get community => widget.controller;

  @override
  void initState() {
    super.initState();
    final profile = widget.controller.profile;
    _name = TextEditingController(text: profile?.name ?? '');
    _avatar = profile?.avatar ?? 0;
    _locked = profile?.nameLocked ?? false;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Loads the server's name into the locked field. False when it is
  /// unavailable: the SnackBar is shown and the next save retries.
  Future<bool> _reloadLockedName() async {
    final reloaded = await widget.controller.reloadProfile();
    final stored = reloaded ? widget.controller.profile?.name : null;
    if (!mounted || !stillOwner) return false;
    setState(() {
      _locked = true;
      _needsReload = stored == null;
      if (stored != null) _name.text = stored;
    });
    if (stored == null) _report(S.cantReach);
    return stored != null;
  }

  Future<void> _save() async {
    if (_saving || !_valid) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    if (_needsReload) {
      final reloaded = await _reloadLockedName();
      if (!mounted || !stillOwner) return;
      if (!reloaded) {
        setState(() => _saving = false);
        return;
      }
    }
    try {
      final saved = await widget.controller.saveProfile(
        name: _trimmed,
        avatar: _avatar,
      );
      // A save the account moved on from saved nothing here; the screen is
      // already closing with that account.
      if (!mounted || !stillOwner) return;
      if (!saved) {
        setState(() => _saving = false);
        return;
      }
      Navigator.of(context).pop(true);
    } on CommunityException catch (error) {
      if (!mounted || !stillOwner) return;
      if (error.failure == CommunityFailure.signedOut) {
        // The session is gone, so Settings no longer shows its Community
        // section; going back is more honest than a reachability line.
        leave();
        return;
      }
      if (error.failure == CommunityFailure.nameLocked) {
        // An admin lock also resets the server name, so the cached one may be
        // stale and a picture-only save has to send the server's current name.
        await _reloadLockedName();
        if (mounted && stillOwner) setState(() => _saving = false);
        return;
      }
      final inline = switch (error.failure) {
        CommunityFailure.nameNotAllowed => S.nameNotAllowed,
        CommunityFailure.nameTooSoon when error.retryAt != null =>
          S.nameTooSoon(monthDay(error.retryAt!)),
        _ => null,
      };
      setState(() {
        _saving = false;
        _error = inline;
      });
      if (inline == null) _report(S.cantReach);
    }
  }

  void _report(String message) {
    // A screen closing with its account reports nothing on the page below.
    if (!mounted || !stillOwner) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _select(int index) => setState(() => _avatar = index);

  @override
  Widget build(BuildContext context) {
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
              Text(S.profileTitle, style: TypeStyles.title),
              const SizedBox(height: 24),
              TextField(
                controller: _name,
                readOnly: _locked,
                style: TypeStyles.body,
                onChanged: (_) => setState(() => _error = null),
                decoration: InputDecoration(
                  labelText: S.displayName,
                  labelStyle: TypeStyles.label,
                  helperText: S.nameHelp,
                  helperMaxLines: 3,
                  errorText: _locked ? S.nameLocked : _error,
                  errorMaxLines: 3,
                  counterText: S.nameCounter(_count),
                ),
              ),
              const SizedBox(height: 24),
              Text(S.picture, style: TypeStyles.meta),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (var i = 0; i < Avatar.count; i++) _picture(i)],
              ),
              const SizedBox(height: 32),
              FilledButton(
                onPressed: _valid && !_saving ? _save : null,
                child: Text(_editing ? S.save : S.join),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _picture(int index) {
    final selected = index == _avatar;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: S.avatarLabel(index),
      onTap: () => _select(index),
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: 48,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => _select(index),
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? Palette.ink : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Avatar(index: index, size: 36),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
