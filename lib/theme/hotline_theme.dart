import 'package:material_ui/material_ui.dart';

class HotlineColors {
  static const night = Color(0xFF06050A);
  static const pink = Color(0xFFFF2E93);
  static const pinkSoft = Color(0xFFFF8CC6);
  static const cyan = Color(0xFF3BE6EA);
  static const chrome = Color(0xFFEFE9F6);
  static const haze = Color(0xFFA99BBF);
  static const card = Color(0xCC120A1C);
}

ThemeData hotlineTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: HotlineColors.pink,
    brightness: Brightness.dark,
    primary: HotlineColors.pink,
    secondary: HotlineColors.cyan,
    surface: HotlineColors.night,
  );
  return ThemeData(
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: HotlineColors.night,
    fontFamily: 'Michroma',
    useMaterial3: true,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: HotlineColors.chrome,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 64,
    ),
    iconTheme: const IconThemeData(
      color: HotlineColors.chrome,
      size: 24,
    ),
    cardTheme: CardThemeData(
      color: HotlineColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0x66FF2E93)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: HotlineColors.pink,
        foregroundColor: Colors.white,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: HotlineColors.cyan,
        side: const BorderSide(color: HotlineColors.cyan),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Color(0xFF120A1C),
    ),
    textTheme: const TextTheme(
      bodyMedium: TextStyle(
        fontFamily: 'Inter Tight',
        color: HotlineColors.chrome,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'Inter Tight',
        color: HotlineColors.chrome,
      ),
    ),
  );
}
