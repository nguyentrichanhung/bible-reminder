import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/refresh_coordinator.dart';
import '../domain/goal.dart';
import '../domain/progress.dart';
import '../domain/usage.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.goal,
    required this.coordinator,
    required this.onEdit,
    required this.onJournal,
  });
  final Goal goal;
  final RefreshCoordinator? coordinator;
  final VoidCallback onEdit;
  final VoidCallback onJournal;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> with WidgetsBindingObserver {
  UsageDay? _usage;
  String? _month;
  String? _year;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  String _key(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _refresh() async {
    final request = ++_request;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    final key = _key(start);
    if (mounted) {
      setState(() {
        _usage = null;
        _month = null;
        _year = null;
      });
    }
    final coordinator = widget.coordinator;
    try {
      final usage = coordinator == null
          ? UsageDay(localDateKey: key, status: UsageStatus.unavailable)
          : await coordinator.refresh(
              DayWindow(
                localDateKey: key,
                startUtc: start.toUtc(),
                endUtc: end.toUtc(),
              ),
            );
      String? month;
      String? year;
      if (coordinator != null) {
        Future<String> total(DateTime first) async {
          final days = await coordinator.store.readDays(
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
          if (valid.isEmpty) return 'chưa có số liệu';
          final count =
              DateTime.utc(start.year, start.month, start.day)
                  .difference(DateTime.utc(first.year, first.month, first.day))
                  .inDays +
              1;
          final minutes =
              valid.fold<int>(0, (sum, day) => sum + day.seconds!) ~/ 60;
          return '$minutes phút${valid.length < count ? ' (chưa đầy đủ)' : ''}';
        }

        month = await total(DateTime(now.year, now.month));
        year = await total(DateTime(now.year));
      }
      if (mounted && request == _request) {
        setState(() {
          _usage = usage;
          _month = month;
          _year = year;
        });
      }
    } catch (_) {
      if (mounted && request == _request) {
        setState(() {
          _usage = UsageDay(localDateKey: key, status: UsageStatus.unavailable);
        });
      }
    }
  }

  Future<void> _openSettings() async {
    try {
      await const MethodChannel('vn.biblereminder/usage')
          .invokeMethod<void>('openUsageAccessSettings');
    } on PlatformException catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Không thể mở cài đặt.')));
      }
    } on MissingPluginException catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Không thể mở cài đặt.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final usage = _usage;
    final progress = usage == null
        ? null
        : GoalProgress.from(widget.goal, usage);
    final minutes = progress?.minutes;
    final message = usage == null
        ? 'Số đo hôm nay chưa sẵn sàng.'
        : switch (usage.status) {
            UsageStatus.measured =>
              minutes! < widget.goal.minutes
                  ? 'Còn ${widget.goal.minutes - minutes} phút'
                  : minutes == widget.goal.minutes
                  ? 'Đã đạt mục tiêu'
                  : 'Vượt ${minutes - widget.goal.minutes} phút',
            UsageStatus.permissionMissing =>
              'Cần quyền truy cập sử dụng để đo.',
            UsageStatus.pending => 'Số đo hôm nay chưa sẵn sàng.',
            UsageStatus.unavailable => 'Môi trường này không thể đo.',
            UsageStatus.reportOnly =>
              'Số liệu chỉ có trong báo cáo trên iPhone.',
          };
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mục tiêu: ${widget.goal.minutes} phút',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            TextButton(
              onPressed: widget.onEdit,
              child: const Text('Sửa mục tiêu'),
            ),
            const Divider(),
            if (minutes != null) ...[
              Text(
                '$minutes phút',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: progress!.fraction),
              const SizedBox(height: 12),
            ],
            Text(message),
            if (usage?.status == UsageStatus.permissionMissing)
              TextButton(
                onPressed: _openSettings,
                child: const Text('Mở cài đặt'),
              ),
            const SizedBox(height: 24),
            const Divider(),
            Text('Tháng này: ${_month ?? 'chưa có số liệu'}'),
            const SizedBox(height: 12),
            Text('Năm nay: ${_year ?? 'chưa có số liệu'}'),
            const SizedBox(height: 12),
            TextButton(
              onPressed: widget.onJournal,
              child: const Text('Xem biểu đồ'),
            ),
          ],
        ),
      ),
    );
  }
}
