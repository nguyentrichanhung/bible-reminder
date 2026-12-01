import 'package:flutter/foundation.dart';

import '../data/local_store.dart';
import '../data/refresh_coordinator.dart';
import '../data/reminder_channel.dart';
import '../data/usage_source.dart';
import '../domain/album.dart';
import '../domain/goal.dart';
import '../domain/milestones.dart';
import '../domain/usage.dart';

/// Single source of app state: settings, catch-up measurement and rewards.
class AppController extends ChangeNotifier {
  AppController({
    required this.store,
    required this._sourceFor,
    DateTime Function()? clock,
    this._deviceOffset,
    TargetPlatform? platform,
    this._reminder,
  }) : _clock = clock ?? DateTime.now,
       _platform = platform ?? defaultTargetPlatform;

  final LocalStore store;
  final UsageSource Function(String? readerPackage) _sourceFor;
  final DateTime Function() _clock;
  final Duration Function()? _deviceOffset;
  final TargetPlatform _platform;
  final ReminderChannel? _reminder;

  bool _loaded = false;
  bool _loadFailed = false;
  bool get loaded => _loaded;
  bool get loadFailed => _loadFailed;

  Goal? goal;
  String? readerPackage;
  String? readerLabel;
  bool onboardingDone = false;
  bool reminderEnabled = false;
  int reminderMinutes = 420;

  UsageDay? today;
  List<UsageDay> days = const [];
  DateTime? anchor;
  Duration reportingOffset = Duration.zero;
  Album? album;
  int monthSeconds = 0;
  int yearSeconds = 0;
  List<Milestone> milestones = const [];

  bool get isAndroid => _platform == TargetPlatform.android;

  UsageSource? _source;
  int _request = 0;
  Future<void>? _loading;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      goal = await store.loadGoal();
      readerPackage = await store.readSetting(Setting.readerPackage);
      readerLabel = await store.readSetting(Setting.readerLabel);
      onboardingDone = await store.readSetting(Setting.onboardingDone) == '1';
      reminderEnabled = await store.readSetting(Setting.reminderEnabled) == '1';
      reminderMinutes =
          int.tryParse(
            await store.readSetting(Setting.reminderMinutes) ?? '',
          ) ??
          420;
    } catch (_) {
      _loadFailed = true;
      notifyListeners();
      return;
    }
    _source = _sourceFor(readerPackage);
    await refresh();
    if (reminderEnabled) {
      await _scheduleReminder(enabled: true, minutes: reminderMinutes);
    }
    _loaded = true;
    notifyListeners();
  }

  /// Measures every local day since install (at most a week) and reloads the
  /// stored totals; only the newest refresh may publish its result.
  Future<void> refresh() async {
    final request = ++_request;
    final instant = _clock();
    final deviceOffset =
        _deviceOffset?.call() ?? instant.toLocal().timeZoneOffset;
    try {
      final offset = await store.reportingOffset(deviceOffset);
      final now = instant.toUtc().add(offset);
      final todayDate = DateTime.utc(now.year, now.month, now.day);
      final todayKey = _dateKey(todayDate);
      final tomorrow = todayDate.add(const Duration(days: 1));
      final yearStart = DateTime.utc(now.year);
      final weekStart = todayDate.subtract(const Duration(days: 6));
      final earliest = weekStart.isBefore(yearStart) ? weekStart : yearStart;

      final measured = await _catchUp(
        request: request,
        instant: instant,
        offset: offset,
        todayDate: todayDate,
      );
      if (request != _request) return;
      final todayDay =
          measured ??
          UsageDay(localDateKey: todayKey, status: UsageStatus.unavailable);
      final stored = await store.readDays(
        _dateKey(earliest),
        _dateKey(tomorrow),
      );
      // R26: every stored measured row counts, today's included; the status
      // only decides whether Today may show a figure.
      int total(String fromKey) => [
        for (final day in stored)
          if (day.localDateKey.compareTo(fromKey) >= 0) day.seconds!,
      ].fold(0, (sum, seconds) => sum + seconds);
      // R27: the journal keeps today's stored measurement when today cannot
      // be measured right now; only the Today card follows the live status.
      final storedToday = stored
          .where((day) => day.localDateKey == todayKey)
          .firstOrNull;
      final history = [
        for (final day in stored)
          if (day.localDateKey != todayKey) day,
        todayDay.status == UsageStatus.measured || storedToday == null
            ? todayDay
            : storedToday,
      ];
      final nextAlbum = await store.readAlbum();
      final nextMilestones = await store.readMilestones();

      if (request != _request) return;
      today = todayDay;
      days = history;
      anchor = now;
      reportingOffset = offset;
      monthSeconds = total(_dateKey(DateTime.utc(now.year, now.month)));
      yearSeconds = total(_dateKey(yearStart));
      album = nextAlbum;
      milestones = nextMilestones;
    } catch (_) {
      if (request != _request) return;
      today = UsageDay(
        localDateKey: _dateKey(instant.toUtc()),
        status: UsageStatus.unavailable,
      );
      days = [today!];
      album = null;
    }
    notifyListeners();
  }

  Future<UsageDay?> _catchUp({
    required int request,
    required DateTime instant,
    required Duration offset,
    required DateTime todayDate,
  }) async {
    final goalMinutes = goal?.minutes;
    final source = _source;
    if (goalMinutes == null || source == null) return null;
    if (isAndroid && readerPackage == null) return null;
    // Each refresh measures through its own guard, so a superseded one cannot
    // store minutes even while it is still waiting on the old reader.
    final coordinator = RefreshCoordinator(
      source: _SupersededSource(source, () => request == _request),
      store: store,
    );
    final installDate = DateTime.tryParse(
      await store.readSetting(Setting.installDate) ?? '',
    );
    var start = todayDate.subtract(const Duration(days: 6));
    if (installDate != null) {
      final installed = DateTime.utc(
        installDate.year,
        installDate.month,
        installDate.day,
      );
      if (installed.isAfter(start)) start = installed;
    }
    UsageDay? result;
    for (
      var date = start;
      !date.isAfter(todayDate);
      date = date.add(const Duration(days: 1))
    ) {
      if (request != _request) return null;
      final day = await coordinator.refresh(
        DayWindow(
          localDateKey: _dateKey(date),
          startUtc: date.subtract(offset),
          endUtc: date.add(const Duration(days: 1)).subtract(offset),
        ),
        observedAt: instant,
        goalMinutes: goalMinutes,
        isToday: date == todayDate,
      );
      if (date == todayDate) result = day;
    }
    return result;
  }

  Future<void> saveGoal(Goal value) async {
    await store.saveGoal(value);
    goal = value;
    await refresh();
    await _scheduleReminder(enabled: reminderEnabled, minutes: reminderMinutes);
  }

  Future<void> setReader(String package, String label) async {
    // Swap before the first await (R17): a refresh that starts while the
    // choice is still being persisted must already measure with the new reader.
    _request++;
    readerPackage = package;
    readerLabel = label;
    _source = _sourceFor(package);
    await store.writeSetting(Setting.readerPackage, package);
    await store.writeSetting(Setting.readerLabel, label);
    await refresh();
    await _scheduleReminder(enabled: reminderEnabled, minutes: reminderMinutes);
  }

  Future<bool> setReminder({required bool enabled, int? minutes}) async {
    final channel = _reminder;
    if (!isAndroid || channel == null) return true;
    if (enabled && !await channel.requestPermission()) {
      await _applyReminder(enabled: false, minutes: reminderMinutes);
      return false;
    }
    await _applyReminder(enabled: enabled, minutes: minutes ?? reminderMinutes);
    return true;
  }

  /// Persists and schedules first, so a write or an alarm that throws leaves
  /// the published state — and the screen — on the previous reminder.
  Future<void> _applyReminder({
    required bool enabled,
    required int minutes,
  }) async {
    try {
      await _writeReminder(enabled, minutes);
      await _scheduleReminder(enabled: enabled, minutes: minutes);
    } catch (_) {
      // Put storage back on the published reminder; the alarm stays as it was.
      try {
        await _writeReminder(reminderEnabled, reminderMinutes);
      } catch (_) {}
      rethrow;
    }
    reminderEnabled = enabled;
    reminderMinutes = minutes;
    notifyListeners();
  }

  Future<void> _writeReminder(bool enabled, int minutes) async {
    await store.writeSetting(Setting.reminderEnabled, enabled ? '1' : '0');
    await store.writeSetting(Setting.reminderMinutes, '$minutes');
  }

  Future<void> _scheduleReminder({
    required bool enabled,
    required int minutes,
  }) async {
    final channel = _reminder;
    if (!isAndroid || channel == null) return;
    if (!enabled) {
      await channel.cancel();
      return;
    }
    await channel.schedule(
      minutesOfDay: minutes,
      package: readerPackage,
      goalMinutes: goal?.minutes ?? 0,
      offset: reportingOffset,
    );
  }

  Future<void> completeOnboarding() async {
    onboardingDone = true;
    await store.writeSetting(Setting.onboardingDone, '1');
    notifyListeners();
  }

  Future<void> markSeen(Set<String> codes) async {
    await store.markMilestonesSeen(codes);
    milestones = await store.readMilestones();
    notifyListeners();
  }

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

/// Drops a measurement whose refresh was superseded, so an old reader cannot
/// write minutes after the user picks another one.
class _SupersededSource implements UsageSource {
  _SupersededSource(this._source, this._isCurrent);

  final UsageSource _source;
  final bool Function() _isCurrent;

  @override
  bool get countsAsMeasurement => _source.countsAsMeasurement;

  @override
  Future<UsageDay> readDay(DayWindow day) async {
    final measured = await _source.readDay(day);
    if (_isCurrent()) return measured;
    return UsageDay(
      localDateKey: day.localDateKey,
      status: UsageStatus.pending,
    );
  }
}
