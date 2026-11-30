import 'package:material_ui/material_ui.dart';

import '../domain/journal.dart';
import '../domain/usage.dart';

class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key, required this.anchor, required this.days});
  final DateTime anchor;
  final List<UsageDay> days;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  JournalPeriod period = JournalPeriod.day;

  String value(int? seconds) =>
      seconds == null ? 'chưa có dữ liệu' : '${seconds ~/ 60} phút';

  @override
  Widget build(BuildContext context) {
    final buckets = Journal.build(period, widget.anchor, widget.days);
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
                      label: '${bucket.fullLabel}: ${value(bucket.seconds)}',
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
                        value(bucket.seconds),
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
