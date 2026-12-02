import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_controller.dart';
import '../community/community_controller.dart';
import '../data/device_apps.dart';
import '../domain/goal.dart';
import '../domain/usage.dart';
import '../ui/editorial_theme.dart';
import '../ui/strings.dart';
import 'admin_posts_screen.dart';
import 'hidden_people_screen.dart';
import 'profile_screen.dart';
import 'start_screen.dart';

const _tileShape = BorderRadius.all(Radius.circular(8));
const _tile = BoxDecoration(
  color: Palette.tile,
  borderRadius: _tileShape,
  border: Border.fromBorderSide(BorderSide(color: Palette.hairline)),
);

final _valueText = TypeStyles.body.copyWith(color: Palette.muted);

/// The version comes from the build so no package lookup is needed.
const _version = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');

/// Reading, reminder, Community and about settings. Everything the Start steps
/// asked for can be changed here.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    required this.community,
  });

  final AppController controller;
  final CommunityController community;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _saving = false;
  bool _deleting = false;

  AppController get _controller => widget.controller;
  CommunityController get _community => widget.community;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
    _community.addListener(_changed);
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    _community.removeListener(_changed);
    super.dispose();
  }

  /// The editors write through the same controller, so the values here follow
  /// whatever they saved.
  void _changed() {
    if (mounted) setState(() {});
  }

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _openUsageAccess() async {
    try {
      await const MethodChannel('vn.biblereminder/usage')
          .invokeMethod<void>('openUsageAccessSettings');
    } on PlatformException {
      _report(S.cantOpenSettings);
    } on MissingPluginException {
      _report(S.cantOpenSettings);
    }
  }

  void _report(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// One reminder write at a time. A denied notification permission comes back
  /// as false, so the switch stays off and the copy says why; a failed write
  /// throws, which leaves the previous reminder on screen.
  Future<void> _setReminder({required bool enabled, int? minutes}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (!await _controller.setReminder(enabled: enabled, minutes: minutes)) {
        _report(S.notificationsOff);
      }
    } catch (_) {
      _report(S.cantSave);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _controller.reminderMinutes ~/ 60,
        minute: _controller.reminderMinutes % 60,
      ),
    );
    if (picked == null || !mounted) return;
    await _setReminder(
      enabled: _controller.reminderEnabled,
      minutes: picked.hour * 60 + picked.minute,
    );
  }

  String _time(BuildContext context) => TimeOfDay(
    hour: _controller.reminderMinutes ~/ 60,
    minute: _controller.reminderMinutes % 60,
  ).format(context);

  /// The local state is already signedOut, so a failing server call has
  /// nothing left to retry (R21).
  Future<void> _signOut() async {
    try {
      await _community.signOut();
    } catch (_) {
      // Nothing to report: the session is gone from this phone either way.
    }
  }

  Future<void> _deleteAccount() async {
    if (_deleting) return;
    // The confirmation is for the account that opened it; a change while it is
    // open cancels it.
    final account = _community.generation;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(S.deleteTitle),
        content: const Text(S.deleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(S.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Palette.ribbon),
            child: const Text(S.deleteAccount),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_community.generation != account) return;
    setState(() => _deleting = true);
    try {
      await _community.deleteAccount();
    } catch (_) {
      _report(S.cantReach);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final android = controller.isAndroid;
    final accessOn = controller.today?.status != UsageStatus.permissionMissing;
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
              Text(S.settings, style: TypeStyles.title),
              _Group(
                title: S.reading,
                rows: [
                  _Row(
                    label: S.dailyGoal,
                    value: S.goalMinutes(controller.goal?.minutes ?? 0),
                    onTap: () => _open(GoalEditScreen(controller: controller)),
                    last: !android,
                  ),
                  if (android) ...[
                    _Row(
                      label: S.readingApp,
                      value: controller.readerLabel,
                      onTap: () =>
                          _open(ReaderEditScreen(controller: controller)),
                    ),
                    _Row(
                      label: S.usageAccess,
                      value: accessOn ? S.on : S.off,
                      onTap: _openUsageAccess,
                      last: true,
                    ),
                  ],
                ],
              ),
              if (android)
                _Group(
                  title: S.reminder,
                  rows: [
                    _Row(
                      label: S.dailyReminder,
                      trailing: Switch(
                        value: controller.reminderEnabled,
                        onChanged: (on) => _setReminder(enabled: on),
                      ),
                    ),
                    _Row(
                      label: S.time,
                      value: _time(context),
                      onTap: _pickTime,
                      last: true,
                    ),
                  ],
                ),
              if (_community.state == CommunityState.member)
                _Group(
                  title: S.community,
                  rows: [
                    _Row(
                      label: S.nameAndPicture,
                      value: _community.profile?.name,
                      onTap: () => _open(ProfileScreen(controller: _community)),
                    ),
                    _Row(
                      label: S.hiddenPeople,
                      onTap: () =>
                          _open(HiddenPeopleScreen(community: _community)),
                    ),
                    _Row(label: S.signOut, onTap: _signOut),
                    _Row(
                      label: S.deleteAccount,
                      labelColor: Palette.ribbon,
                      onTap: _deleting ? null : _deleteAccount,
                      last: true,
                    ),
                  ],
                ),
              if (_community.profile?.isAdmin ?? false)
                _Group(
                  title: S.admin,
                  rows: [
                    _Row(
                      label: S.allPosts,
                      onTap: () =>
                          _open(AdminPostsScreen(community: _community)),
                      last: true,
                    ),
                  ],
                ),
              _Group(
                title: S.about,
                rows: [_Row(label: S.version, value: _version, last: true)],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A mono header over one white tile of rows.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: TypeStyles.meta),
          const SizedBox(height: 8),
          Container(
            decoration: _tile,
            // Keeps the row ink inside the tile's rounded corners.
            clipBehavior: Clip.antiAlias,
            child: Column(children: rows),
          ),
        ],
      ),
    );
  }
}

/// One 48dp row in a group: a label, an optional right-aligned value, and a
/// rule below until the tile's last row. A row that leads somewhere is one
/// button that announces its value. [labelColor] marks a destructive row.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    this.value,
    this.trailing,
    this.onTap,
    this.labelColor,
    this.last = false,
  });

  final String label;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? labelColor;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: last
          ? null
          : const BoxDecoration(
              border: Border(bottom: BorderSide(color: Palette.rule)),
            ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: labelColor == null
                  ? TypeStyles.body
                  : TypeStyles.body.copyWith(color: labelColor),
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 12),
            Flexible(
              child: Text(value!, style: _valueText, textAlign: TextAlign.end),
            ),
          ],
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    if (onTap == null) return MergeSemantics(child: content);
    return Semantics(
      button: true,
      label: value == null ? label : '$label, $value',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}

/// The goal editor as a page. Today's goal pill and Settings both open it;
/// Save lands the write before the page closes, and a failed write keeps the
/// editor up so it can be tried again.
class GoalEditScreen extends StatefulWidget {
  const GoalEditScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<GoalEditScreen> createState() => _GoalEditScreenState();
}

class _GoalEditScreenState extends State<GoalEditScreen> {
  bool _saving = false;

  Future<void> _save(Goal value) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.controller.saveGoal(value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(S.cantSave)));
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(S.dailyGoal)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: GoalPicker(
            initial: widget.controller.goal?.minutes ?? 20,
            actionLabel: S.save,
            onDone: _save,
          ),
        ),
      ),
    );
  }
}

/// The reader picker as a page. Choosing an app saves it and comes back; a
/// failed write keeps the list up.
class ReaderEditScreen extends StatefulWidget {
  const ReaderEditScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<ReaderEditScreen> createState() => _ReaderEditScreenState();
}

class _ReaderEditScreenState extends State<ReaderEditScreen> {
  bool _saving = false;

  Future<void> _save(ReaderApp app) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.controller.setReader(app.package, app.label);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(S.cantSave)));
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(S.readingApp)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ReaderPicker(
            loadApps: listReaderApps,
            selected: widget.controller.readerPackage,
            onDone: _save,
          ),
        ),
      ),
    );
  }
}
