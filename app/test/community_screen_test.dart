import 'package:bible_reminder/data/goal_store.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/screens/community_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('community tab is private at 320 dp and ${scale}x text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = InMemoryGoalStore();
      await store.save(Goal.parse('15')!);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: MyApp(store: store),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trang chung'));
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate((widget) => widget is CommunityScreen),
        findsOneWidget,
      );
      expect(
        MediaQuery.textScalerOf(tester.element(find.byType(CommunityScreen)))
            .scale(1),
        scale,
      );
      expect(find.text('Chưa có bài đăng'), findsOneWidget);
      expect(
        find.text('Trang chung chưa có bài đăng trong phiên bản này.'),
        findsOneWidget,
      );
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join(' ');
      expect(
        texts,
        isNot(
          matches(
            RegExp(r'\d|phút|mục tiêu|mảnh|chia sẻ', caseSensitive: false),
          ),
        ),
      );
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
