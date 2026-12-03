import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_controller.dart';
import '../data/device_apps.dart';
import '../domain/goal.dart';
import '../domain/usage.dart';
import '../ui/editorial_theme.dart';
import '../ui/strings.dart';

/// The step heading is a size down from [TypeStyles.title] so four steps fit
/// the small phones this app ships on.
const _stepTitle = TextStyle(
  fontFamily: 'Newsreader',
  fontSize: 28,
  height: 1.15,
  fontWeight: FontWeight.w400,
  fontVariations: [FontVariation('wght', 400)],
);

const _tileShape = BorderRadius.all(Radius.circular(8));

class StartScreen extends StatefulWidget {
  const StartScreen({super.key, required this.controller, this.loadApps});

  final AppController controller;
  final Future<List<ReaderApp>> Function()? loadApps;

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> with WidgetsBindingObserver {
  static const _goalStep = 0, _readerStep = 1, _accessStep = 2;
  static const _reminderStep = 3;

  late int _step;
  late int _minutes;
  ReaderApp? _reader;
  late int _reminderMinutes;
  bool _saving = false;

  bool get _isAndroid => widget.controller.isAndroid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final controller = widget.controller;
    _minutes = controller.goal?.minutes ?? 20;
    _reminderMinutes = controller.reminderMinutes;
    final package = controller.readerPackage;
    if (package != null) {
      _reader = ReaderApp(
        package: package,
        label: controller.readerLabel ?? package,
      );
    }
    // A goal stored before this release only needs the remaining steps.
    _step = controller.goal != null && _isAndroid ? _readerStep : _goalStep;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAccess();
  }

  /// Coming back from the Android settings screen with access on moves on.
  Future<void> _checkAccess() async {
    if (_step != _accessStep) return;
    await widget.controller.refresh();
    if (!mounted || _step != _accessStep) return;
    if (widget.controller.today?.status != UsageStatus.permissionMissing) {
      _goTo(_reminderStep);
    }
  }

  void _goTo(int step) => setState(() => _step = step);

  Future<void> _saveGoal(Goal goal) => _runOnce(
    () async {
      await widget.controller.saveGoal(goal);
      if (!_isAndroid) await widget.controller.completeOnboarding();
    },
    () async {
      _minutes = goal.minutes;
      if (_isAndroid) _goTo(_readerStep);
    },
  );

  Future<void> _chooseReader() {
    final reader = _reader;
    if (reader == null) return Future<void>.value();
    return _runOnce(
      () => widget.controller.setReader(reader.package, reader.label),
      () async => _goTo(_accessStep),
    );
  }

  /// Runs one write at a time: taps arriving while it is in flight are dropped,
  /// and a step the user has already left is not advanced again.
  Future<void> _runOnce(
    Future<void> Function() write,
    Future<void> Function()? next,
  ) async {
    if (_saving) return;
    setState(() => _saving = true);
    final step = _step;
    var failed = false;
    try {
      await write();
    } catch (_) {
      failed = true;
      _reportCantSave();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (failed || !mounted || _step != step) return;
    if (next != null) await next();
  }

  /// A failed write keeps the step as it is so the button can be tapped again.
  void _reportCantSave() {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(S.cantSave)));
  }

  Future<void> _openUsageAccess() async {
    try {
      await const MethodChannel('vn.biblereminder/usage')
          .invokeMethod<void>('openUsageAccessSettings');
    } on PlatformException {
      _reportCantOpenSettings();
    } on MissingPluginException {
      _reportCantOpenSettings();
    }
  }

  void _reportCantOpenSettings() {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(S.cantOpenSettings)));
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _reminderMinutes ~/ 60,
        minute: _reminderMinutes % 60,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _reminderMinutes = picked.hour * 60 + picked.minute);
    }
  }

  Future<void> _turnOnReminder() => _finishOnboarding(enabled: true);

  Future<void> _skipReminder() => _finishOnboarding(enabled: false);

  /// The reminder and the completion are one guarded write: a denied notification
  /// permission still finishes with the reminder off, and a failed write leaves
  /// the step — and the button — as they were.
  Future<void> _finishOnboarding({required bool enabled}) => _runOnce(() async {
    final on = await widget.controller.setReminder(
      enabled: enabled,
      minutes: enabled ? _reminderMinutes : null,
    );
    if (enabled && !on) _reportNotificationsOff();
    await widget.controller.completeOnboarding();
  }, null);

  void _reportNotificationsOff() {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(S.notificationsOff)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Palette.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          // The step scrolls as one: the action stays at the bottom while there
          // is room and comes into view when the keyboard, a small screen or a
          // large text setting takes the space away.
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _StepMarks(
                        count: _isAndroid ? 4 : 1,
                        current: _isAndroid ? _step : 0,
                      ),
                      const SizedBox(height: 24),
                      Text(_title, style: _stepTitle),
                      const SizedBox(height: 24),
                      Expanded(child: _stepBody()),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String get _title => switch (_step) {
    _goalStep => S.goalTitle,
    _readerStep => S.readerTitle,
    _accessStep => S.accessTitle(_reader?.label ?? ''),
    _ => S.reminderTitle,
  };

  Widget _stepBody() => switch (_step) {
    _goalStep => GoalPicker(
      initial: _minutes,
      actionLabel: S.cont,
      onDone: _saveGoal,
    ),
    _readerStep => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReaderPicker(
          loadApps: widget.loadApps ?? listReaderApps,
          selected: _reader?.package,
          onDone: (app) => setState(() => _reader = app),
        ),
        const Spacer(),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _reader == null || _saving ? null : _chooseReader,
          child: const Text(S.cont),
        ),
      ],
    ),
    _accessStep => _accessBody(),
    _ => _reminderBody(),
  };

  Widget _accessBody() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(S.accessBody, style: _mutedBody),
      const SizedBox(height: 24),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: _tile,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(S.inSettings, style: TypeStyles.meta),
            const SizedBox(height: 8),
            Text(S.accessPath, style: TypeStyles.body),
          ],
        ),
      ),
      const Spacer(),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _openUsageAccess,
        child: const Text(S.openSettings),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: () => _goTo(_reminderStep),
        child: const Text(S.notNow),
      ),
    ],
  );

  Widget _reminderBody() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      InkWell(
        onTap: _pickReminderTime,
        borderRadius: _tileShape,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          decoration: _tile,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_clock(_reminderMinutes), style: _clockStyle),
              const SizedBox(height: 8),
              Text(S.everyDay, style: _mutedLabel),
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
      Text(S.reminderQuiet, style: _mutedBody),
      const Spacer(),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _turnOnReminder,
        child: const Text(S.turnOnReminder),
      ),
      const SizedBox(height: 8),
      TextButton(onPressed: _skipReminder, child: const Text(S.skip)),
    ],
  );
}

const _tile = BoxDecoration(
  color: Palette.tile,
  borderRadius: _tileShape,
  border: Border.fromBorderSide(BorderSide(color: Palette.hairline)),
);

final _mutedLabel = TypeStyles.label.copyWith(color: Palette.muted);
final _mutedBody = TypeStyles.body.copyWith(color: Palette.muted);
final _clockStyle = TypeStyles.figure.copyWith(fontSize: 64);

/// `7:00`, 24-hour, matching the mono-free time in the mockup.
String _clock(int minutes) =>
    '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';

class _StepMarks extends StatelessWidget {
  const _StepMarks({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var index = 0; index < count; index++)
          Container(
            width: 20,
            height: 3,
            margin: EdgeInsets.only(right: index == count - 1 ? 0 : 4),
            decoration: BoxDecoration(
              color: index <= current ? Palette.ribbon : Palette.hairline,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    );
  }
}

/// The daily goal: a typed figure between two steppers, quick picks, and the
/// screen's primary action.
class GoalPicker extends StatefulWidget {
  const GoalPicker({
    super.key,
    required this.initial,
    required this.onDone,
    required this.actionLabel,
  });

  final int initial;
  final ValueChanged<Goal> onDone;
  final String actionLabel;

  @override
  State<GoalPicker> createState() => _GoalPickerState();
}

class _GoalPickerState extends State<GoalPicker> {
  late final TextEditingController _field = TextEditingController(
    text: '${widget.initial}',
  );
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _set(int minutes) {
    setState(() {
      _field.text = '$minutes';
      _error = null;
    });
  }

  void _step(int delta) {
    final goal = Goal.parse(_field.text);
    if (goal == null) return setState(() => _error = S.goalError);
    _set((goal.minutes + delta).clamp(1, 180));
  }

  void _submit() {
    final goal = Goal.parse(_field.text);
    if (goal == null) return setState(() => _error = S.goalError);
    setState(() => _error = null);
    widget.onDone(goal);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 32),
        Row(
          children: [
            _RoundButton(
              icon: Icons.remove,
              label: S.decrease,
              onPressed: () => _step(-1),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: Column(
                children: [
                  TextField(
                    controller: _field,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: TypeStyles.display,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                  Text(S.minutes, style: _mutedLabel),
                ],
              ),
            ),
            const SizedBox(width: 24),
            _RoundButton(
              icon: Icons.add,
              label: S.increase,
              onPressed: () => _step(1),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in const [10, 15, 20, 30])
              _Chip(
                minutes: preset,
                selected: int.tryParse(_field.text) == preset,
                onPressed: () => _set(preset),
              ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TypeStyles.label),
          ),
        const Spacer(),
        FilledButton(onPressed: _submit, child: Text(widget.actionLabel)),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.minutes,
    required this.selected,
    required this.onPressed,
  });

  final int minutes;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(24),
        // Shrink-wrap the pill; the box around it keeps the 48dp tap target.
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? Palette.ink : Palette.tile,
              border: Border.all(
                color: selected ? Palette.ink : Palette.hairline,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Text(
              '$minutes',
              textAlign: TextAlign.center,
              style: TypeStyles.weighted(
                TypeStyles.label,
                selected ? FontWeight.w500 : FontWeight.w400,
              ).copyWith(color: selected ? Palette.tile : Palette.ink),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: const CircleBorder(),
          backgroundColor: Palette.tile,
          side: const BorderSide(color: Palette.hairline),
        ),
        child: Icon(icon, semanticLabel: label),
      ),
    );
  }
}

/// Installed apps, Bible apps first; the rest wait behind [S.showAllApps].
class ReaderPicker extends StatefulWidget {
  const ReaderPicker({
    super.key,
    required this.loadApps,
    this.selected,
    required this.onDone,
  });

  final Future<List<ReaderApp>> Function() loadApps;
  final String? selected;
  final void Function(ReaderApp) onDone;

  @override
  State<ReaderPicker> createState() => _ReaderPickerState();
}

class _ReaderPickerState extends State<ReaderPicker> {
  List<ReaderApp>? _apps;
  bool _showAll = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final apps = await widget.loadApps();
    if (mounted) setState(() => _apps = rankReaderApps(apps));
  }

  @override
  Widget build(BuildContext context) {
    final apps = _apps;
    if (apps == null) return const SizedBox.shrink();
    if (apps.isEmpty) {
      return Text(S.noApps, style: _mutedLabel);
    }
    final bible = apps.where(isBibleApp).toList();
    final selected = apps.where((app) => app.package == widget.selected);
    final collapsed = !_showAll && bible.isNotEmpty;
    final shown = collapsed
        ? [
            ...bible,
            if (selected.isNotEmpty && !isBibleApp(selected.first))
              selected.first,
          ]
        : apps;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final app in shown)
          _ReaderTile(
            app: app,
            selected: app.package == widget.selected,
            onTap: widget.onDone,
          ),
        if (collapsed)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _showAll = true),
              child: const Text(S.showAllApps),
            ),
          ),
      ],
    );
  }
}

class _ReaderTile extends StatelessWidget {
  const _ReaderTile({
    required this.app,
    required this.selected,
    required this.onTap,
  });

  final ReaderApp app;
  final bool selected;
  final void Function(ReaderApp) onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => onTap(app),
        borderRadius: _tileShape,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Palette.tile,
            borderRadius: _tileShape,
            border: Border.all(
              color: selected ? Palette.ink : Palette.hairline,
            ),
          ),
          child: Row(
            children: [
              _AppIcon(app: app),
              const SizedBox(width: 12),
              Expanded(
                child: Text(app.label, style: TypeStyles.body),
              ),
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? Palette.ink : Palette.hairline,
                    width: selected ? 5 : 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.app});

  final ReaderApp app;

  @override
  Widget build(BuildContext context) {
    final icon = app.icon;
    if (icon == null) {
      final letter = app.label.isEmpty ? '?' : app.label[0].toUpperCase();
      return Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Palette.ink,
          borderRadius: _tileShape,
        ),
        child: Text(
          letter,
          style: TypeStyles.weighted(
            TypeStyles.label,
            FontWeight.w500,
          ).copyWith(color: Palette.tile),
        ),
      );
    }
    return ClipRRect(
      borderRadius: _tileShape,
      child: Image.memory(icon, width: 36, height: 36, fit: BoxFit.cover),
    );
  }
}
