import 'package:bible_reminder/data/goal_store.dart';
import 'package:bible_reminder/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('first launch shows goal setup', (tester) async {
    await tester.pumpWidget(MyApp(store: InMemoryGoalStore()));
    await tester.pumpAndSettle();
    expect(find.text('Thiết lập mục tiêu'), findsOneWidget);
    expect(find.text('Tiếp tục'), findsOneWidget);
  });
}
