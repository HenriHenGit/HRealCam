import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppTheme {
  /// Signature GS25 brand blue (#0072CE) and sky cyan accent (#00A9E0)
  static const Color gs25Blue = Color(0xFF0072CE);
  static const Color gs25SkyBlue = Color(0xFF00A9E0);
  static const Color gs25BrightBlue = Color(0xFF2B9BFF);

  static ThemeData get lightTheme {
    final scheme = ColorScheme.fromSeed(
      seedColor: gs25Blue,
      brightness: Brightness.light,
      primary: gs25Blue,
      secondary: gs25SkyBlue,
      surface: const Color(0xFFF5F9FD),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF5F9FD),
      appBarTheme: const AppBarTheme(
        backgroundColor: gs25Blue,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: gs25Blue.withValues(alpha: 0.12)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gs25Blue,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    final scheme = ColorScheme.fromSeed(
      seedColor: gs25Blue,
      brightness: Brightness.dark,
      primary: gs25BrightBlue,
      secondary: gs25SkyBlue,
      surface: const Color(0xFF0E1621),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF0B121B),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF101C2C),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF152233),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: gs25BrightBlue.withValues(alpha: 0.18)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gs25Blue,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }
}

class ThemeController extends ValueNotifier<ThemeMode> {
  static const _prefsKey = 'app_theme_mode_v1';

  ThemeController() : super(ThemeMode.dark);

  static final ThemeController instance = ThemeController();

  bool get isDark => value == ThemeMode.dark;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved == 'light') {
        value = ThemeMode.light;
      } else {
        value = ThemeMode.dark;
      }
    } catch (_) {}
  }

  Future<void> toggle() async {
    value = isDark ? ThemeMode.light : ThemeMode.dark;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, isDark ? 'dark' : 'light');
    } catch (_) {}
  }
}
