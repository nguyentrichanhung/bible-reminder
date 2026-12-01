import 'package:bible_reminder/data/goal_store.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Goal.parse accepts only integers from 1 to 180', () {
    expect(Goal.parse('1')?.minutes, 1);
    expect(Goal.parse('180')?.minutes, 180);
    for (final value in ['', '0', '181', '1.5', '-1', 'abc']) {
      expect(Goal.parse(value), isNull, reason: value);
    }
  });

  testWidgets('first launch saves only on confirmation and switches tabs', (
    tester,
  ) async {
    final store = InMemoryGoalStore();
    await tester.pumpWidget(MyApp(store: store));
    await tester.pumpAndSettle();
    expect(await store.load(), isNull);
    expect(find.text('Tiếp tục'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '25');
    expect(await store.load(), isNull);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect((await store.load())?.minutes, 25);
    for (final label in ['Hôm nay', 'Nhật ký', 'Bộ tranh', 'Trang chung']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          label == 'Hôm nay'
              ? 'Mục tiêu: 25 phút'
              : label == 'Nhật ký'
              ? 'Chi tiết'
              : label == 'Bộ tranh'
              ? 'Hạt giống'
              : 'Chưa có bài đăng',
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('selected navigation indicator renders in monochrome', (
    tester,
  ) async {
    await tester.pumpWidget(
      MyApp(store: InMemoryGoalStore(initialGoal: Goal.parse('30'))),
    );
    await tester.pumpAndSettle();

    void expectIndicatorIsMonochrome(int index) {
      final indicator = find.byType(NavigationIndicator).at(index);
      final ink = tester.widget<Ink>(
        find.descendant(of: indicator, matching: find.byType(Ink)),
      );
      final color = (ink.decoration! as ShapeDecoration).color!;
      expect(color.r, color.g);
      expect(color.g, color.b);
    }

    expectIndicatorIsMonochrome(0);
    await tester.tap(find.text('Nhật ký').last);
    await tester.pumpAndSettle();
    expectIndicatorIsMonochrome(1);
  });

  testWidgets('invalid input reports error and does not save', (tester) async {
    final store = InMemoryGoalStore();
    await tester.pumpWidget(MyApp(store: store));
    await tester.pumpAndSettle();
    for (final value in ['', '0', '181', '1.5']) {
      await tester.enterText(find.byType(TextField), value);
      await tester.tap(find.text('Tiếp tục'));
      await tester.pump();
      expect(find.text('Vui lòng nhập số phút từ 1 đến 180.'), findsOneWidget);
      expect(await store.load(), isNull);
    }
  });

  testWidgets('stepper announces the action and stops at boundaries', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(MyApp(store: InMemoryGoalStore()));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Giảm một phút'), findsOneWidget);
    expect(find.bySemanticsLabel('Tăng một phút'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1');
    await tester.tap(find.text('−'));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.text('+'));
    await tester.pump();
    expect(find.text('2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '180');
    await tester.tap(find.text('+'));
    await tester.pump();
    expect(find.text('180'), findsOneWidget);
    await tester.tap(find.text('−'));
    await tester.pump();
    expect(find.text('179'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('existing goal skips setup; cancelling edit preserves it', (
    tester,
  ) async {
    final store = InMemoryGoalStore(initialGoal: Goal.parse('30'));
    await tester.pumpWidget(MyApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Mục tiêu: 30 phút'), findsOneWidget);
    expect(find.text('Tiếp tục'), findsNothing);
    await tester.tap(find.text('Sửa mục tiêu'));
    await tester.pumpAndSettle();
    expect(find.text('30'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '40');
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect((await store.load())?.minutes, 30);
    expect(find.text('Mục tiêu: 30 phút'), findsOneWidget);
  });
}
