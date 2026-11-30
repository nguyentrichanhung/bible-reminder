import 'package:bible_reminder/data/goal_store.dart';
import 'package:bible_reminder/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a failed store open shows a data-preserving startup error', (
    tester,
  ) async {
    var attempts = 0;
    await startApp(() async {
      attempts++;
      throw StateError('incompatible database');
    });
    await tester.pumpAndSettle();
    expect(
      find.text('Không thể mở dữ liệu. Dữ liệu hiện có không bị thay đổi.'),
      findsOneWidget,
    );
    expect(find.text('Thiết lập mục tiêu'), findsNothing);
    expect(attempts, 1);
  });
  testWidgets('first launch shows goal setup', (tester) async {
    await tester.pumpWidget(MyApp(store: InMemoryGoalStore()));
    await tester.pumpAndSettle();
    expect(find.text('Thiết lập mục tiêu'), findsOneWidget);
    expect(find.text('Tiếp tục'), findsOneWidget);
  });
}
