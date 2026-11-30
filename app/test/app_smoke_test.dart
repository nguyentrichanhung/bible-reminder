import 'package:bible_reminder/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the app name', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('Bible Reminder'), findsOneWidget);
  });
}
