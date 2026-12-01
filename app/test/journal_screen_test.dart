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

Finder filledCircles(Color color) => find.byWidgetPredicate((widget) {
  if (widget is! Container) return false;
  final decoration = widget.decoration;
  return decoration is BoxDecoration &&
      decoration.shape == BoxShape.circle &&
      decoration.color == color;
});

Finder rings(Color color) => find.byWidgetPredicate((widget) {
  if (widget is! Container) return false;
  final decoration = widget.decoration;
  return decoration is BoxDecoration &&
      decoration.shape == BoxShape.circle &&
      decoration.color == null &&
      decoration.border is Border &&
      (decoration.border! as Border).top.color == color;
});

String _fullDate(int day) => longDate(DateTime.utc(2026, 3, day));

Color? numberColor(WidgetTester tester, int day) =>
    tester.widget<Text>(find.text('$day')).style?.color;

Color? segmentColor(WidgetTester tester, String label) {
  final pill = tester.widget<Container>(
    find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
  );
  final decoration = pill.decoration!;
  return decoration is BoxDecoration
      ? decoration.color
      : (decoration as ShapeDecoration).color;
}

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
        '${longDate(DateTime.utc(2026, 12, 1))}: ${formatDuration(14 * 60)}',
      ),
    );
    expect(today.left, greaterThanOrEqualTo(0));
    expect(today.right, lessThanOrEqualTo(390));
    expect(today.bottom, lessThanOrEqualTo(844));
    expect(
      tester
          .getRect(
            find.bySemanticsLabel(
              '${longDate(DateTime.utc(2026, 11, 26))}: '
              '${formatDuration(12 * 60)}',
            ),
          )
          .left,
      lessThan(today.left),
    );
    semantics.dispose();
  });

  testWidgets('the goal label stays clear of a bar taller than the goal', (
    tester,
  ) async {
    await show(
      tester,
      anchor: DateTime.utc(2026, 3, 15),
      days: [
        day('2026-03-13', 5 * 60),
        day('2026-03-14', 10 * 60),
        day('2026-03-15', 30 * 60),
      ],
    );

    expect(find.text(S.goalMinutes(20)), findsOneWidget);
    final bar = tester.getRect(ribbonShapes());
    final label = tester.getRect(find.text(S.goalMinutes(20)));
    // Today's bar reaches past the goal line, where the label used to sit.
    expect(bar.top, lessThan(label.bottom));
    expect(label.overlaps(bar), isFalse);
  });

  testWidgets('month calendar marks each day state', (tester) async {
    final today = DateTime.utc(2026, 3, 15);
    await show(
      tester,
      anchor: today,
      days: [
        day('2026-03-02', 30 * 60),
        day('2026-03-03', 5 * 60),
        day('2026-03-04', 0),
      ],
    );
    await tester.tap(find.text(S.periods[1]));
    await tester.pumpAndSettle();

    expect(find.text(formatDuration(35 * 60)), findsOneWidget);
    expect(
      find.text('${S.soFar(monthName(3))} · ${S.reachedOn(1)}'),
      findsOneWidget,
    );
    expect(filledCircles(Palette.ink), findsOneWidget);
    expect(rings(Palette.ink), findsOneWidget);
    expect(numberColor(tester, 2), Colors.white);
    expect(numberColor(tester, 3), Palette.ink);
    // A measured zero-second day reads plain, like a day without data.
    expect(numberColor(tester, 4), Palette.ink);
    expect(numberColor(tester, 10), Palette.ink);
    expect(numberColor(tester, 20), Palette.muted);
    // Today has no reading yet: red number, no ring.
    expect(numberColor(tester, 15), Palette.ribbon);
    expect(rings(Palette.ribbon), findsNothing);
    expect(find.text(S.legend), findsOneWidget);

    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel('${_fullDate(2)}: ${S.goalReached}'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('${_fullDate(3)}: ${formatDuration(5 * 60)}'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('${_fullDate(4)}: ${formatDuration(0)}'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('${_fullDate(10)}: ${S.noData}'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('${_fullDate(20)}: ${S.noData}'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('reached today is a red circle with a white number', (
    tester,
  ) async {
    final today = DateTime.utc(2026, 3, 15);
    await show(tester, anchor: today, days: [day('2026-03-15', 20 * 60)]);
    await tester.tap(find.text(S.periods[1]));
    await tester.pumpAndSettle();

    expect(filledCircles(Palette.ribbon), findsOneWidget);
    expect(numberColor(tester, 15), Colors.white);
    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel('${longDate(today)}: ${S.goalReached}'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('today with some reading gets the red ring', (tester) async {
    await show(
      tester,
      anchor: DateTime.utc(2026, 3, 15),
      days: [day('2026-03-15', 5 * 60)],
    );
    await tester.tap(find.text(S.periods[1]));
    await tester.pumpAndSettle();

    expect(rings(Palette.ribbon), findsOneWidget);
    expect(filledCircles(Palette.ribbon), findsNothing);
    expect(numberColor(tester, 15), Palette.ribbon);
  });

  testWidgets('month and year open with today on screen', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final today = DateTime.utc(2026, 3, 15);
    await show(
      tester,
      anchor: today,
      days: [day('2026-03-02', 5 * 60), day('2026-03-15', 30 * 60)],
    );

    await tester.tap(find.text(S.periods[1]));
    await tester.pumpAndSettle();
    final cell = tester.getRect(
      find.bySemanticsLabel('${longDate(today)}: ${S.goalReached}'),
    );
    expect(cell.left, greaterThanOrEqualTo(0));
    expect(cell.right, lessThanOrEqualTo(390));
    expect(cell.bottom, lessThanOrEqualTo(844));

    await tester.tap(find.text(S.periods[2]));
    await tester.pumpAndSettle();
    // The March bar carries the whole month, not just today.
    final bar = tester.getRect(
      find.bySemanticsLabel(
        '${monthName(3)} 2026: ${formatDuration(35 * 60)}',
      ),
    );
    expect(bar.left, greaterThanOrEqualTo(0));
    expect(bar.right, lessThanOrEqualTo(390));
    expect(bar.bottom, lessThanOrEqualTo(844));
    semantics.dispose();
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

  testWidgets('a period with nothing measured shows No data, not 0 min', (
    tester,
  ) async {
    await show(tester, anchor: DateTime.utc(2024, 3, 15), days: const []);
    expect(find.text(S.noData), findsNWidgets(8));
    expect(find.text(formatDuration(0)), findsNothing);
  });

  testWidgets('period segments are pills inside a pill on the spacing scale', (
    tester,
  ) async {
    await show(tester, anchor: DateTime.utc(2024, 3, 15), days: _week);
    final track = [
      for (final element in find
          .ancestor(
            of: find.text(S.periods[0]),
            matching: find.byType(Container),
          )
          .evaluate())
        element.widget,
    ].whereType<Container>().toList();
    final decorations = [
      for (final container in track)
        if (container.decoration case final ShapeDecoration decoration)
          decoration,
    ];

    expect(decorations, hasLength(2));
    for (final decoration in decorations) {
      expect(decoration.shape, isA<StadiumBorder>());
    }
    expect(track.last.padding, const EdgeInsets.all(4));
  });

  testWidgets('the selected period is a black pill with white text', (
    tester,
  ) async {
    await show(tester, anchor: DateTime.utc(2024, 3, 15), days: _week);

    expect(segmentColor(tester, S.periods[0]), Palette.ink);
    expect(
      tester.widget<Text>(find.text(S.periods[0])).style?.color,
      Palette.tile,
    );
    expect(segmentColor(tester, S.periods[1]), Colors.transparent);
    expect(
      tester.widget<Text>(find.text(S.periods[1])).style?.color,
      Palette.ink,
    );

    await tester.tap(find.text(S.periods[1]));
    await tester.pumpAndSettle();
    expect(segmentColor(tester, S.periods[1]), Palette.ink);
    expect(
      tester.widget<Text>(find.text(S.periods[1])).style?.color,
      Palette.tile,
    );
    expect(segmentColor(tester, S.periods[0]), Colors.transparent);
    expect(
      tester.widget<Text>(find.text(S.periods[0])).style?.color,
      Palette.ink,
    );
  });
}
