import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../domain/goal.dart';
import '../domain/progress.dart';
import '../domain/usage.dart';
import '../ui/strings.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.goal,
    required this.usage,
    required this.month,
    required this.year,
    required this.onEdit,
    required this.onJournal,
  });
  final Goal goal;
  final UsageDay? usage;
  final String? month;
  final String? year;
  final VoidCallback onEdit;
  final VoidCallback onJournal;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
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
    final usage = widget.usage;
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
            UsageStatus.readerMissing => S.readerMissing,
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
            Text(
              'Tháng này (tính đến hôm nay): ${widget.month ?? 'chưa có số liệu'}',
            ),
            const SizedBox(height: 12),
            Text(
              'Năm nay (tính đến hôm nay): ${widget.year ?? 'chưa có số liệu'}',
            ),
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
