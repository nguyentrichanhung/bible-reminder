import 'package:bible_reminder/ui/editorial_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void expectWght(TextStyle? style, String reason) {
  expect(style?.fontVariations, [
    FontVariation(
      'wght',
      (style!.fontWeight ?? FontWeight.w400).value.toDouble(),
    ),
  ], reason: reason);
}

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
    expect(selected?.color, Palette.ink);
    expect(selected?.fontWeight, FontWeight.w500);
    expect(selected?.fontVariations, [const FontVariation('wght', 500)]);

    expect(tester.widget<Icon>(find.byIcon(Icons.edit)).color, Palette.muted);
    expect(
      tester.widget<Text>(find.text('Journal')).style?.color,
      Palette.muted,
    );
  });

  test('button labels render at weight 500', () {
    final labels = [
      editorialTheme.filledButtonTheme.style?.textStyle,
      editorialTheme.outlinedButtonTheme.style?.textStyle,
      editorialTheme.textButtonTheme.style?.textStyle,
    ];
    for (final label in labels) {
      final style = label?.resolve(const {});
      expect(style?.fontWeight, FontWeight.w500);
      expect(style?.fontVariations, [const FontVariation('wght', 500)]);
    }
  });

  testWidgets('a themed FilledButton paints its label at weight 500', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: editorialTheme,
        home: Scaffold(
          body: Center(
            child: FilledButton(onPressed: () {}, child: const Text('Continue')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final paragraph = tester.widget<RichText>(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.byType(RichText),
      ),
    );
    final style = paragraph.text.style!;
    expect(style.fontWeight, FontWeight.w500);
    expect(style.fontVariations, [const FontVariation('wght', 500)]);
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
      expectWght(entry.value, entry.key);
    }
  });

  test('the theme text styles drive the wght axis too', () {
    final text = editorialTheme.textTheme;
    final styles = {
      'displayLarge': text.displayLarge,
      'displayMedium': text.displayMedium,
      'displaySmall': text.displaySmall,
      'headlineLarge': text.headlineLarge,
      'headlineMedium': text.headlineMedium,
      'headlineSmall': text.headlineSmall,
      'titleLarge': text.titleLarge,
      'titleMedium': text.titleMedium,
      'titleSmall': text.titleSmall,
      'bodyLarge': text.bodyLarge,
      'bodyMedium': text.bodyMedium,
      'bodySmall': text.bodySmall,
      'labelLarge': text.labelLarge,
      'labelMedium': text.labelMedium,
      'labelSmall': text.labelSmall,
    };
    for (final entry in styles.entries) {
      expectWght(entry.value, entry.key);
    }
    expectWght(text.labelLarge, 'labelLarge');
    expectWght(text.bodyMedium, 'bodyMedium');
  });
}
