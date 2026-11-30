import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';

import 'data/android_usage_source.dart';
import 'data/goal_store.dart';
import 'data/ios_usage_source.dart';
import 'data/local_store.dart';
import 'data/refresh_coordinator.dart';
import 'data/usage_source.dart';
import 'data/usage_source_factory.dart';
import 'domain/album.dart';
import 'domain/usage.dart';
import 'domain/goal.dart';
import 'screens/album_screen.dart';
import 'screens/community_screen.dart';
import 'screens/goal_setup_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/today_screen.dart';
import 'ui/editorial_theme.dart';

Future<void> main() => startApp(LocalStore.open);

Future<void> startApp(Future<GoalStore> Function() openStore) async {
  WidgetsFlutterBinding.ensureInitialized();
  final GoalStore store;
  try {
    store = await openStore();
  } catch (_) {
    runApp(
      MaterialApp(
        title: 'Bible Reminder',
        theme: editorialTheme,
        home: const Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Không thể mở dữ liệu. Dữ liệu hiện có không bị thay đổi.',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  runApp(
    MyApp(
      store: store,
      usageSource: createUsageSource(
        platform: defaultTargetPlatform,
        readerPackage: const String.fromEnvironment('READER_PACKAGE'),
      ),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    required this.store,
    this.usageSource,
    this.clock,
    this.deviceOffset,
    this.onRefreshStarted,
  });
  final GoalStore store;
  final UsageSource? usageSource;
  final DateTime Function()? clock;
  final Duration Function()? deviceOffset;
  final void Function(Future<void>)? onRefreshStarted;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  late Future<Goal?> _initialGoal;
  Goal? _goal;
  bool _editing = false;
  int _tab = 0;
  RefreshCoordinator? _coordinator;
  UsageDay? _usage;
  Album? _album;
  bool _albumError = false;
  String? _month;
  String? _year;
  List<UsageDay> _journalDays = [];
  DateTime? _journalAnchor;
  Duration _reportingOffset = Duration.zero;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _initialGoal = widget.store.load();
    final store = widget.store;
    if (store is LocalStore) {
      final source =
          widget.usageSource ??
          createUsageSource(platform: defaultTargetPlatform, readerPackage: '');
      _coordinator = RefreshCoordinator(
        source: source,
        store: store,
        sourceKey: source is AndroidUsageSource
            ? source.readerPackage
            : 'platform',
      );
    }
    WidgetsBinding.instance.addObserver(this);
    _startRefresh();
  }

  void _startRefresh() {
    final refresh = _refresh();
    widget.onRefreshStarted?.call(refresh);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _startRefresh();
  }

  String _key(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _refresh() async {
    final request = ++_request;
    final instant = widget.clock?.call() ?? DateTime.now();
    final deviceOffset =
        widget.deviceOffset?.call() ?? instant.toLocal().timeZoneOffset;
    var key = _key(instant.toUtc().add(deviceOffset));
    setState(() {
      _usage = null;
      _albumError = false;
      _month = null;
      _year = null;
      _journalDays = [];
      _journalAnchor = null;
    });
    final coordinator = _coordinator;
    try {
      final offset = coordinator == null
          ? deviceOffset
          : await coordinator.store.reportingOffset(deviceOffset);
      final now = instant.toUtc().add(offset);
      final start = DateTime.utc(now.year, now.month, now.day);
      final end = DateTime.utc(now.year, now.month, now.day + 1);
      key = _key(start);
      final yesterday = DateTime.utc(now.year, now.month, now.day - 1);
      Future<UsageDay> measure(DateTime from, DateTime until) =>
          coordinator!.refresh(
            DayWindow(
              localDateKey: _key(from),
              startUtc: from.subtract(offset),
              endUtc: until.subtract(offset),
            ),
            observedAt: instant,
          );
      final usage = coordinator == null
          ? UsageDay(localDateKey: key, status: UsageStatus.unavailable)
          : (await Future.wait([
              measure(yesterday, start),
              measure(start, end),
            ])).last;
      Future<String> total(DateTime first) async {
        final days = coordinator == null
            ? <UsageDay>[]
            : await coordinator.store.readDays(
                coordinator.sourceKey,
                _key(first),
                _key(end),
              );
        final valid = days
            .where(
              (day) =>
                  day.localDateKey != key ||
                  usage.status == UsageStatus.measured,
            )
            .toList();
        final count =
            DateTime.utc(start.year, start.month, start.day)
                .difference(DateTime.utc(first.year, first.month, first.day))
                .inDays +
            1;
        final missing = count - valid.length;
        final value = valid.isEmpty
            ? 'chưa có số liệu'
            : '${valid.fold<int>(0, (sum, day) => sum + day.seconds!) ~/ 60} phút';
        return '$value${missing > 0 ? ' (thiếu $missing ngày)' : ''}';
      }

      final album = coordinator == null
          ? Album.evaluate(0, {})
          : await coordinator.store.readAlbum(coordinator.sourceKey);
      final month = await total(DateTime.utc(now.year, now.month));
      final yearStart = DateTime.utc(now.year);
      final year = await total(yearStart);
      final weekStart = DateTime.utc(now.year, now.month, now.day - 6);
      final journalDays = coordinator == null
          ? <UsageDay>[]
          : await coordinator.store.readDays(
              coordinator.sourceKey,
              _key(weekStart.isBefore(yearStart) ? weekStart : yearStart),
              _key(end),
            );
      journalDays.removeWhere((day) => day.localDateKey == key);
      journalDays.add(usage);
      if (mounted && request == _request) {
        setState(() {
          _usage = usage;
          _album = album;
          _month = month;
          _year = year;
          _journalDays = journalDays;
          _journalAnchor = now;
          _reportingOffset = offset;
        });
      }
    } catch (_) {
      if (mounted && request == _request) {
        setState(() {
          _albumError = true;
          _usage = UsageDay(localDateKey: key, status: UsageStatus.unavailable);
          _journalDays = [_usage!];
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Bible Reminder',
    theme: editorialTheme,
    home: FutureBuilder<Goal?>(
      future: _initialGoal,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(child: Text('Không thể tải mục tiêu.')),
          );
        }
        final goal = _goal ?? snapshot.data;
        if (goal == null || _editing) {
          return GoalSetupScreen(
            initialGoal: goal,
            onSave: (value) async {
              await widget.store.save(value);
              if (mounted) {
                setState(() {
                  _goal = value;
                  _editing = false;
                });
              }
            },
            onCancel: goal == null
                ? null
                : () => setState(() => _editing = false),
          );
        }
        const labels = ['Hôm nay', 'Nhật ký', 'Bộ tranh', 'Trang chung'];
        const icons = [
          Icons.today_outlined,
          Icons.book_outlined,
          Icons.image_outlined,
          Icons.people_outline,
        ];
        return Scaffold(
          appBar: AppBar(title: Text(labels[_tab])),
          body: _tab == 0
              ? TodayScreen(
                  goal: goal,
                  usage: _usage,
                  month: _month,
                  year: _year,
                  onEdit: () => setState(() => _editing = true),
                  onJournal: () => setState(() => _tab = 1),
                )
              : _tab == 1
              ? JournalScreen(
                  anchor: _journalAnchor ?? DateTime.now(),
                  days: _journalDays,
                  reportingOffset: _reportingOffset,
                )
              : _tab == 2
              ? AlbumScreen(
                  album: _album,
                  hasError: _albumError,
                  appleReportOnly:
                      _coordinator?.source is IOSUsageSource ||
                      _usage?.status == UsageStatus.reportOnly,
                )
              : const CommunityScreen(),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (index) => setState(() => _tab = index),
            destinations: [
              for (var i = 0; i < labels.length; i++)
                NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
            ],
          ),
        );
      },
    ),
  );
}
