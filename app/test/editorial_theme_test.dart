import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Ink;

void main() {
  testWidgets('selected tab is a white icon on the ink pill with an ink label', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: editorialTheme,
        home: Scaffold(
          bottomNavigationBar: NavigationBar(
            selectedIndex: 0,
            destinations: [
              NavigationDestination(
                icon: Builder(
                  builder: (context) => Icon(
                    Icons.book,
                    color: IconTheme.of(context).color,
                  ),
                ),
                label: 'Today',
              ),
              NavigationDestination(
                icon: Builder(
                  builder: (context) => Icon(
                    Icons.edit,
                    color: IconTheme.of(context).color,
                  ),
                ),
                label: 'Journal',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<Icon>(find.byIcon(Icons.book)).color, Colors.white);
    final selected = tester.widget<Text>(find.text('Today')).style;
    expect(selected?.color, Ink.ink);
    expect(selected?.fontWeight, FontWeight.w500);
    expect(selected?.fontVariations, [const FontVariation('wght', 500)]);

    expect(tester.widget<Icon>(find.byIcon(Icons.edit)).color, Ink.muted);
    expect(tester.widget<Text>(find.text('Journal')).style?.color, Ink.muted);
  });

  test('every TypeStyle drives the wght axis of its bundled family', () {
    final styles = {
      'title': TypeStyles.title,
      'display': TypeStyles.display,
      'figure': TypeStyles.figure,
      'verse': TypeStyles.verse,
      'body': TypeStyles.body,
      'label': TypeStyles.label,
      'meta': TypeStyles.meta,
    };
    for (final entry in styles.entries) {
      final style = entry.value;
      expect(style.fontVariations, [
        FontVariation('wght', (style.fontWeight ?? FontWeight.w400).value.toDouble()),
      ], reason: entry.key);
    }
  });
}
