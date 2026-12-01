import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/screens/journal_screen.dart';
import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:bible_reminder/ui/format.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A fully measured day unless [observedAt] says it was read before its end.
UsageDay day(String key, int seconds, {int? goalMinutes, DateTime? observedAt}) =>
    UsageDay(
      localDateKey: key,
      status: UsageStatus.measured,
      seconds: seconds,
      observedAt: observedAt ?? DateTime.utc(2030),
      goalMinutes: goalMinutes,
    );

/// A week ending 15 March 2024: 3 days at goal, one partial, one missing.
final _week = [
  day('2024-03-09', 25 * 60),
  day('2024-03-10', 10 * 60),
  day('2024-03-12', 30 * 60),
  day(
    '2024-03-13',
    15 * 60,
    observedAt: DateTime.utc(2024, 3, 13, 10),
  ),
  day('2024-03-14', 5 * 60),
  day('2024-03-15', 20 * 60),
];

Future<void> show(
  WidgetTester tester, {
  required DateTime anchor,
  required List<UsageDay> days,
  int goalMinutes = 20,
}) => tester.pumpWidget(
  MaterialApp(
    theme: editorialTheme,
    home: Scaffold(
      body: JournalScreen(
        anchor: anchor,
        days: days,
        goalMinutes: goalMinutes,
      ),
    ),
  ),
);

Finder filledCircles() => find.byWidgetPredicate((widget) {
  if (widget is! Container) return false;
  final decoration = widget.decoration;
  return decoration is BoxDecoration &&
      decoration.shape == BoxShape.circle &&
      decoration.color == Palette.ink;
});

Finder rings() => find.byWidgetPredicate((widget) {
  if (widget is! Container) return false;
  final decoration = widget.decoration;
  return decoration is BoxDecoration &&
      decoration.shape == BoxShape.circle &&
      decoration.color == null &&
      decoration.border is Border;
});

Finder ribbonShapes() => find.byWidgetPredicate((widget) {
  if (widget is! Container) return false;
  final decoration = widget.decoration;
  return decoration is BoxDecoration && decoration.color == Palette.ribbon;
});

void main() {
  testWidgets('week caption counts reached days and lists newest first', (
    tester,
  ) async {
    await show(tester, anchor: DateTime.utc(2024, 3, 15), days: _week);

    expect(find.text(S.periods[0]), findsOneWidget);
    expect(find.text(formatDuration(105 * 60)), findsOneWidget);
    expect(
      find.text('Mar 9 – Mar 15 · ${S.reachedOn(3)}'),
      findsOneWidget,
    );

    expect(find.text(S.today), findsOneWidget);
    expect(find.text('Thu, Mar 14'), findsOneWidget);
    expect(find.text('15 min · ${S.partial}'), findsOneWidget);
    expect(find.text(S.noData), findsOneWidget);

    final today = tester.getTopLeft(find.text(S.today)).dy;
    final earlier = tester.getTopLeft(find.text('Thu, Mar 14')).dy;
    expect(today, lessThan(earlier));
  });

  testWidgets('chart opens on the week and keeps today on screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      anchor: DateTime.utc(2026, 12, 1),
      days: [
        day('2026-11-26', 12 * 60),
        day('2026-11-27', 25 * 60),
        day('2026-12-01', 14 * 60),
      ],
    );

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            (widget.axisDirection == AxisDirection.left ||
                widget.axisDirection == AxisDirection.right),
      ),
      findsNothing,
    );

    final today = tester.getRect(
      find.bySemanticsLabel(
        '${shortDate(DateTime.utc(2026, 12, 1))}: ${formatDuration(14 * 60)}',
      ),
    );
    expect(today.left, greaterThanOrEqualTo(0));
    expect(today.right, lessThanOrEqualTo(390));
    expect(today.bottom, lessThanOrEqualTo(844));
    expect(
      tester
          .getRect(
            find.bySemanticsLabel(
              '${shortDate(DateTime.utc(2026, 11, 26))}: '
              '${formatDuration(12 * 60)}',
            ),
          )
          .left,
      lessThan(today.left),
    );
    semantics.dispose();
  });

  testWidgets('month calendar marks reached, ring and plain days', (
    tester,
  ) async {
    await show(
      tester,
      anchor: DateTime.utc(2026, 3, 15),
      days: [
        day('2026-03-02', 30 * 60),
        day('2026-03-03', 5 * 60),
        day('2026-03-04', 30 * 60, goalMinutes: 40),
      ],
    );
    await tester.tap(find.text(S.periods[1]));
    await tester.pumpAndSettle();

    expect(find.text(formatDuration(65 * 60)), findsOneWidget);
    expect(
      find.text('${S.soFar(monthName(3))} · ${S.reachedOn(1)}'),
      findsOneWidget,
    );
    expect(filledCircles(), findsOneWidget);
    // 3 and 4 March were measured but the goal was not reached: one at the
    // current goal, one at its own 40 min goal.
    expect(rings(), findsNWidgets(2));
    expect(find.text('10'), findsOneWidget);
    expect(tester.widget<Text>(find.text('15')).style?.color, Palette.ribbon);
    expect(find.text(S.legend), findsOneWidget);
  });

  testWidgets('year has 12 bars and the current month is red', (tester) async {
    await show(
      tester,
      anchor: DateTime.utc(2026, 3, 15),
      days: [
        day('2026-01-10', 5 * 60),
        day('2026-02-02', 30 * 60),
        day('2026-03-02', 30 * 60),
      ],
    );
    await tester.tap(find.text(S.periods[2]));
    await tester.pumpAndSettle();

    final semantics = tester.ensureSemantics();
    for (var month = 1; month <= 12; month++) {
      expect(
        find.bySemanticsLabel(RegExp('^${monthName(month)} 2026: ')),
        findsOneWidget,
      );
    }
    expect(
      find.bySemanticsLabel('${monthName(3)} 2026: ${formatDuration(30 * 60)}'),
      findsOneWidget,
    );
    expect(ribbonShapes(), findsOneWidget);
    expect(find.text('J'), findsNWidgets(3));
    expect(find.text('D'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('period pills keep 48dp targets and semantic labels', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, anchor: DateTime.utc(2024, 3, 15), days: _week);
    for (final label in S.periods) {
      final target = find.bySemanticsLabel(label);
      expect(target, findsOneWidget);
      expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
    }
    semantics.dispose();
  });
}
