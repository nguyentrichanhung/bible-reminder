import 'package:material_ui/material_ui.dart';

import '../domain/journal.dart';
import '../domain/usage.dart';
import '../ui/editorial_theme.dart';
import '../ui/format.dart';
import '../ui/strings.dart';

const _barArea = 120.0;
// Room above the bars for the goal label, so it never leaves the chart.
const _goalRoom = 32.0;
// Right gutter holding the goal label, so no bar can sit under it. Sized for
// `S.goalMinutes` at the default text scale; longer text wraps inside it.
const _goalGutter = 72.0;
const _barShape = BorderRadius.vertical(top: Radius.circular(6));
const _barPadding = EdgeInsets.symmetric(horizontal: 4);

final _dashes = Palette.ink.withValues(alpha: 0.35);

/// `15 min · partial`, or `No data` when nothing was measured.
String _value(JournalBucket bucket) {
  final seconds = bucket.seconds;
  if (seconds == null) return S.noData;
  final partial = bucket.hasPartialDay ? ' · ${S.partial}' : '';
  return '${formatDuration(seconds)}$partial';
}

/// Months read `March 2026`; days use the long form for semantics.
String _bucketDate(JournalBucket bucket) => bucket.isMonth
    ? '${monthName(bucket.start.month)} ${bucket.start.year}'
    : longDate(bucket.start);

/// The state a calendar day announces: the goal, its minutes, or no data.
String _dayState(JournalBucket bucket) =>
    bucket.goalReached ? S.goalReached : _value(bucket);

class JournalScreen extends StatefulWidget {
  const JournalScreen({
    super.key,
    required this.anchor,
    required this.days,
    required this.goalMinutes,
    this.reportingOffset = Duration.zero,
  });
  final DateTime anchor;
  final List<UsageDay> days;
  final int goalMinutes;
  final Duration reportingOffset;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  JournalPeriod _period = JournalPeriod.week;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.utc(
      widget.anchor.year,
      widget.anchor.month,
      widget.anchor.day,
    );
    final buckets = Journal.build(
      _period,
      widget.anchor,
      widget.days,
      currentGoalMinutes: widget.goalMinutes,
      reportingOffset: widget.reportingOffset,
    );
    final measured = buckets.any((bucket) => bucket.seconds != null);
    final total = buckets.fold<int>(
      0,
      (sum, bucket) => sum + (bucket.seconds ?? 0),
    );
    final reached = buckets.fold<int>(
      0,
      (sum, bucket) => sum + bucket.reachedDays,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(S.tabs[1], style: TypeStyles.title),
            const SizedBox(height: 16),
            _periods(),
            const SizedBox(height: 24),
            Text(
              measured ? formatDuration(total) : S.noData,
              style: TypeStyles.figure,
            ),
            const SizedBox(height: 4),
            Text(_caption(buckets, today, reached), style: TypeStyles.meta),
            const SizedBox(height: 24),
            ..._body(buckets, today),
          ],
        ),
      ),
    );
  }

  Widget _periods() => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: Palette.ink.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        for (final (index, period) in JournalPeriod.values.indexed)
          Expanded(
            child: Semantics(
              button: true,
              selected: period == _period,
              child: InkWell(
                onTap: () => setState(() => _period = period),
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: period == _period
                        ? Palette.ink
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    S.periods[index],
                    style: TypeStyles.weighted(
                      TypeStyles.label,
                      period == _period
                          ? FontWeight.w500
                          : FontWeight.w400,
                    ).copyWith(
                      color: period == _period
                          ? Palette.tile
                          : Palette.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  String _caption(List<JournalBucket> buckets, DateTime today, int reached) =>
      switch (_period) {
        JournalPeriod.week =>
          '${monthDay(buckets.first.start)} – ${monthDay(today)} · '
              '${S.reachedOn(reached)}',
        JournalPeriod.month =>
          '${S.soFar(monthName(today.month))} · ${S.reachedOn(reached)}',
        JournalPeriod.year =>
          '${S.soFar('${today.year}')} · ${S.reachedOn(reached)}',
      };

  List<Widget> _body(List<JournalBucket> buckets, DateTime today) =>
      switch (_period) {
        JournalPeriod.week => [
          _Bars(
            buckets: buckets,
            isCurrent: (bucket) => bucket.start == today,
            axisLabel: weekdayInitial,
            goalSeconds: widget.goalMinutes * 60,
          ),
          const SizedBox(height: 24),
          _dayList(buckets, today),
        ],
        JournalPeriod.month => [
          _calendar(buckets, today),
          const SizedBox(height: 16),
          Text(S.legend, style: TypeStyles.meta),
        ],
        JournalPeriod.year => [
          _Bars(
            buckets: buckets,
            isCurrent: (bucket) => bucket.start.month == today.month,
            axisLabel: (date) => monthName(date.month).substring(0, 1),
          ),
        ],
      };

  Widget _dayList(List<JournalBucket> buckets, DateTime today) => Column(
    children: [
      for (final bucket in buckets.reversed)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Palette.hairline)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  bucket.start == today ? S.today : shortDate(bucket.start),
                  style: TypeStyles.body,
                ),
              ),
              const SizedBox(width: 16),
              Text(_value(bucket), style: TypeStyles.body),
            ],
          ),
        ),
    ],
  );

  Widget _calendar(List<JournalBucket> buckets, DateTime today) {
    final cells = <JournalBucket?>[
      ...List<JournalBucket?>.filled(buckets.first.start.weekday - 1, null),
      ...buckets,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    // 1 January 2024 was a Monday, so the header runs Monday to Sunday.
    final monday = DateTime.utc(2024);
    return Column(
      children: [
        Row(
          children: [
            for (var day = 0; day < 7; day++)
              Expanded(
                child: Text(
                  weekdayInitial(monday.add(Duration(days: day))),
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TypeStyles.meta,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (var row = 0; row < cells.length; row += 7)
          Row(
            children: [
              for (var column = 0; column < 7; column++)
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: _dayMark(cells[row + column], today),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _dayMark(JournalBucket? bucket, DateTime today) {
    if (bucket == null) return const SizedBox.shrink();
    final isToday = bucket.start == today;
    // A zero-second day reads as plain as a day without data.
    final reading = bucket.seconds != null && bucket.seconds! > 0;
    final number = bucket.goalReached
        ? Colors.white
        : isToday
        ? Palette.ribbon
        : bucket.start.isAfter(today)
        ? Palette.muted
        : Palette.ink;
    final decoration = bucket.goalReached
        ? BoxDecoration(
            shape: BoxShape.circle,
            color: isToday ? Palette.ribbon : Palette.ink,
          )
        : reading
        ? BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              width: 1.5,
              color: isToday ? Palette.ribbon : Palette.ink,
            ),
          )
        : null;
    return Semantics(
      label: '${_bucketDate(bucket)}: ${_dayState(bucket)}',
      excludeSemantics: true,
      child: Center(
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: decoration,
          child: Text(
            '${bucket.start.day}',
            style: TypeStyles.label.copyWith(color: number),
          ),
        ),
      ),
    );
  }
}

/// Bars share one scale so a day can be read against the goal line.
class _Bars extends StatelessWidget {
  const _Bars({
    required this.buckets,
    required this.isCurrent,
    required this.axisLabel,
    this.goalSeconds,
  });

  final List<JournalBucket> buckets;
  final bool Function(JournalBucket) isCurrent;
  final String Function(DateTime) axisLabel;
  final int? goalSeconds;

  @override
  Widget build(BuildContext context) {
    final goal = goalSeconds;
    final measuredMax = buckets.fold<int>(
      0,
      (max, bucket) =>
          bucket.seconds != null && bucket.seconds! > max ? bucket.seconds! : max,
    );
    final scale = [measuredMax, goal ?? 0, 1].reduce((a, b) => a > b ? a : b);
    final goalY = goal == null
        ? 0.0
        : _barArea * (goal / scale).clamp(0.0, 1.0);
    return Column(
      children: [
        SizedBox(
          height: _barArea + (goal == null ? 0 : _goalRoom),
          child: Stack(
            children: [
              if (goal != null) ...[
                Positioned(
                  left: 0,
                  right: _goalGutter,
                  bottom: goalY,
                  child: SizedBox(
                    height: 1,
                    child: CustomPaint(painter: _Dashes(_dashes)),
                  ),
                ),
                Positioned(
                  right: 0,
                  width: _goalGutter,
                  bottom: goalY + 2,
                  child: Text(
                    S.goalMinutes(goal ~/ 60),
                    textAlign: TextAlign.right,
                    style: TypeStyles.meta,
                  ),
                ),
              ],
              Positioned(
                left: 0,
                right: goal == null ? 0 : _goalGutter,
                bottom: 0,
                height: _barArea,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final bucket in buckets)
                      Expanded(
                        child: Semantics(
                          label: '${_bucketDate(bucket)}: ${_value(bucket)}',
                          excludeSemantics: true,
                          child: Padding(
                            padding: _barPadding,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (bucket.seconds == null)
                                  SizedBox(
                                    height: 5,
                                    child: CustomPaint(
                                      painter: _Dashes(_dashes),
                                    ),
                                  )
                                else
                                  Container(
                                    height: (_barArea *
                                            bucket.seconds! /
                                            scale)
                                        .clamp(3.0, _barArea).toDouble(),
                                    decoration: BoxDecoration(
                                      color: isCurrent(bucket)
                                          ? Palette.ribbon
                                          : Palette.ink,
                                      borderRadius: _barShape,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: EdgeInsets.only(right: goal == null ? 0 : _goalGutter),
          child: Row(
            children: [
              for (final bucket in buckets)
                Expanded(
                  child: Padding(
                    padding: _barPadding,
                    child: Text(
                      axisLabel(bucket.start),
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: TypeStyles.meta,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Dashes extends CustomPainter {
  const _Dashes(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawRect(
        Rect.fromLTWH(
          x,
          0,
          (3.0).clamp(0.0, size.width - x).toDouble(),
          size.height,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Dashes oldDelegate) => oldDelegate.color != color;
}
