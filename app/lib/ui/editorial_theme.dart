import 'package:material_ui/material_ui.dart';

final editorialTheme = ThemeData(
  useMaterial3: true,
  scaffoldBackgroundColor: Colors.white,
  colorScheme: const ColorScheme.light(
    primary: Color(0xff111111),
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: Color(0xff111111),
    error: Color(0xff111111),
  ),
  appBarTheme: const AppBarTheme(backgroundColor: Colors.white, elevation: 0),
  dividerColor: const Color(0xff111111),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
  ),
);
