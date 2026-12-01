import 'package:material_ui/material_ui.dart';

import '../domain/journal.dart';
import '../domain/usage.dart';

class JournalScreen extends StatefulWidget {
  const JournalScreen({
    super.key,
    required this.anchor,
    required this.days,
    this.reportingOffset = Duration.zero,
  });
  final DateTime anchor;
  final List<UsageDay> days;
  final Duration reportingOffset;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  JournalPeriod period = JournalPeriod.day;

  String value(int? seconds) =>
      seconds == null ? 'chưa có dữ liệu' : '${seconds ~/ 60} phút';

  String bucketValue(JournalBucket bucket) =>
      '${value(bucket.seconds)}${bucket.hasPartialDay ? ' · bản ghi một phần' : ''}${bucket.measuredDays > 0 && bucket.missingDays > 0 ? ' · thiếu ${bucket.missingDays} ngày' : ''}';

  String statusMessage(UsageDay day) {
    final date = DateTime.parse(day.localDateKey);
    final message = switch (day.status) {
      UsageStatus.pending => 'Số đo chưa sẵn sàng.',
      UsageStatus.unavailable => 'Không thể đo.',
      UsageStatus.permissionMissing => 'Cần quyền truy cập sử dụng.',
      _ => '',
    };
    return '${date.day}/${date.month}/${date.year}: $message';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.days.any((day) => day.status == UsageStatus.reportOnly)) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Số liệu chỉ có trong báo cáo Apple Screen Time.'),
      );
    }
    final buckets = Journal.build(
      period,
      widget.anchor,
      widget.days,
      reportingOffset: widget.reportingOffset,
    );
    final measured = buckets.where((bucket) => bucket.seconds != null);
    final total = measured.isEmpty
        ? null
        : measured.fold<int>(0, (sum, bucket) => sum + bucket.seconds!);
    final missing = buckets.fold<int>(
      0,
      (sum, bucket) => sum + bucket.missingDays,
    );
    final maximum = measured.fold<int>(
      0,
      (max, bucket) => bucket.seconds! > max ? bucket.seconds! : max,
    );
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final item in JournalPeriod.values)
                  ChoiceChip(
                    label: Text(switch (item) {
                      JournalPeriod.day => 'Ngày',
                      JournalPeriod.month => 'Tháng',
                      JournalPeriod.year => 'Năm',
                    }),
                    selected: item == period,
                    onSelected: (_) => setState(() => period = item),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            for (final day in widget.days)
              if (day.status != UsageStatus.measured) Text(statusMessage(day)),
            Text(
              'Tổng (tính đến hôm nay): ${value(total)} (thiếu $missing ngày)',
            ),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final bucket in buckets)
                    Semantics(
                      label: '${bucket.fullLabel}: ${bucketValue(bucket)}',
                      excludeSemantics: true,
                      child: SizedBox(
                        width: 80,
                        child: Column(
                          children: [
                            SizedBox(
                              height: 120,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: bucket.seconds == null
                                    ? const SizedBox(
                                        width: 24,
                                        height: 20,
                                        child: Center(child: Text('—')),
                                      )
                                    : Container(
                                        width: 24,
                                        height: bucket.seconds == 0
                                            ? 3
                                            : 3 +
                                                  117 *
                                                      bucket.seconds! /
                                                      maximum,
                                        color: Colors.black,
                                      ),
                              ),
                            ),
                            Text(bucket.axisLabel, maxLines: 1),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text('Chi tiết', style: Theme.of(context).textTheme.titleLarge),
            for (final bucket in buckets)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(child: Text(bucket.fullLabel)),
                    Expanded(
                      child: Text(
                        bucketValue(bucket),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
