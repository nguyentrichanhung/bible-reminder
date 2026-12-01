import 'package:material_ui/material_ui.dart';

/// Paper-and-ink palette from the v1 design.
abstract final class Ink {
  static const canvas = Color(0xfff7f7f5);
  static const tile = Color(0xffffffff);
  static const hairline = Color(0xffe6e6e6);
  static const rule = Color(0xfff1f1f1);
  static const ink = Color(0xff000000);
  static const muted = Color(0xff555555);
  static const ribbon = Color(0xff9e2b25);
  static const cream = Color(0xfff4ecd6);
  static const locked = Color(0xffe9e4da);
}

/// Newsreader for reading, Inter Tight for the interface, JetBrains Mono for
/// dates and secondary facts.
abstract final class TypeStyles {
  static const title = TextStyle(fontFamily: 'Newsreader', fontSize: 30);
  static const display = TextStyle(
    fontFamily: 'Newsreader',
    fontSize: 88,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  static const figure = TextStyle(fontFamily: 'Newsreader', fontSize: 44);
  static const verse = TextStyle(
    fontFamily: 'Newsreader',
    fontSize: 17,
    height: 1.45,
  );
  static const body = TextStyle(fontFamily: 'InterTight', fontSize: 15);
  static const label = TextStyle(fontFamily: 'InterTight', fontSize: 13);
  static const meta = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 11,
    color: Ink.muted,
  );
}

final editorialTheme = ThemeData(
  useMaterial3: true,
  fontFamily: 'InterTight',
  scaffoldBackgroundColor: Ink.canvas,
  colorScheme: const ColorScheme.light(
    primary: Ink.ink,
    onPrimary: Colors.white,
    primaryContainer: Color(0xffeeeeee),
    onPrimaryContainer: Ink.ink,
    secondary: Ink.ink,
    onSecondary: Colors.white,
    secondaryContainer: Color(0xffeeeeee),
    onSecondaryContainer: Ink.ink,
    tertiary: Ink.ink,
    onTertiary: Colors.white,
    tertiaryContainer: Color(0xffeeeeee),
    onTertiaryContainer: Ink.ink,
    surface: Ink.tile,
    onSurface: Ink.ink,
    surfaceDim: Color(0xffdddddd),
    surfaceBright: Ink.tile,
    surfaceContainerLowest: Ink.tile,
    surfaceContainerLow: Color(0xfffafafa),
    surfaceContainer: Color(0xfff5f5f5),
    surfaceContainerHigh: Color(0xffeeeeee),
    surfaceContainerHighest: Color(0xffe0e0e0),
    onSurfaceVariant: Color(0xff444444),
    outline: Color(0xff777777),
    outlineVariant: Color(0xffcccccc),
    shadow: Ink.ink,
    scrim: Ink.ink,
    inverseSurface: Color(0xff303030),
    onInverseSurface: Colors.white,
    inversePrimary: Color(0xffcccccc),
    surfaceTint: Colors.transparent,
    error: Ink.ink,
    onError: Colors.white,
    errorContainer: Color(0xffeeeeee),
    onErrorContainer: Ink.ink,
  ),
  appBarTheme: const AppBarTheme(backgroundColor: Ink.canvas, elevation: 0),
  dividerTheme: const DividerThemeData(color: Ink.rule),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: Ink.ink,
      foregroundColor: Colors.white,
      minimumSize: const Size(64, 48),
      shape: const StadiumBorder(),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      backgroundColor: Ink.tile,
      foregroundColor: Ink.ink,
      side: const BorderSide(color: Ink.hairline),
      minimumSize: const Size(48, 48),
      shape: const StadiumBorder(),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
  ),
  navigationBarTheme: NavigationBarThemeData(
    elevation: 0,
    indicatorColor: Ink.ink,
    indicatorShape: const StadiumBorder(),
    iconTheme: WidgetStateProperty.resolveWith(
      (states) => IconThemeData(
        color: states.contains(WidgetState.selected) ? Colors.white : Ink.muted,
      ),
    ),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (states) => TypeStyles.label.copyWith(
        color: states.contains(WidgetState.selected) ? Colors.white : Ink.muted,
      ),
    ),
  ),
);
