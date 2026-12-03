import 'dart:io';

import 'package:bible_reminder/domain/album.dart';
import 'package:bible_reminder/ui/widgets/painting_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox.square(dimension: 120, child: child)),
  ),
);

void main() {
  testWidgets('locked pieces are covered', (t) async {
    final semantics = t.ensureSemantics();
    await t.pumpWidget(
      wrap(PaintingView(state: PictureState(albumPictures[0], {0}, null))),
    );
    expect(find.byKey(const ValueKey('locked-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('locked-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('locked-0')), findsNothing);
    expect(find.bySemanticsLabel('The Seed, 1 of 3 pieces'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('dividers stay until every piece is revealed', (t) async {
    await t.pumpWidget(
      wrap(PaintingView(state: PictureState(albumPictures[0], {0}, null))),
    );
    expect(find.byKey(const ValueKey('divider-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('divider-2')), findsOneWidget);

    await t.pumpWidget(
      wrap(
        PaintingView(
          state: PictureState(albumPictures[0], {0, 1, 2}, DateTime(2026)),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('divider-1')), findsNothing);
    expect(find.byKey(const ValueKey('divider-2')), findsNothing);
    expect(find.byKey(const ValueKey('locked-0')), findsNothing);
  });

  test(
    'every painting asset declares a 300x300 viewBox within the size budget',
    () async {
      for (final p in albumPictures) {
        final svg = File('assets/paintings/${p.id}.svg').readAsStringSync();
        expect(svg, contains('viewBox="0 0 300 300"'));
        expect(svg.length, lessThan(6144));
      }
    },
  );
}
