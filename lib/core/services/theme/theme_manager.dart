import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'app_theme_data.dart';

class ThemeManager extends ChangeNotifier {
  static final ThemeManager instance = ThemeManager._();
  ThemeManager._();

  ThemeMode _themeMode = ThemeMode.dark;
  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  bool isEffectiveDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static const String _prefKey = 'preferred_theme_mode';

  Future<void> loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey) ?? 'dark';
      switch (saved) {
        case 'light':
          _themeMode = ThemeMode.light;
          break;
        case 'system':
          _themeMode = ThemeMode.system;
          break;
        default:
          _themeMode = ThemeMode.dark;
          break;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      String val = 'dark';
      if (mode == ThemeMode.light) val = 'light';
      if (mode == ThemeMode.system) val = 'system';
      await prefs.setString(_prefKey, val);
    } catch (_) {}
  }

  Future<void> toggleTheme() async {
    if (_themeMode == ThemeMode.dark) {
      await setThemeMode(ThemeMode.light);
    } else {
      await setThemeMode(ThemeMode.dark);
    }
  }
}

class AppColors {
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color background(BuildContext context) =>
      isDark(context) ? const Color(0xFF09090B) : const Color(0xFFFAFAFA);

  static Color surface(BuildContext context) =>
      isDark(context) ? const Color(0xFF121215) : const Color(0xFFFFFFFF);

  static Color surfaceSubtle(BuildContext context) =>
      isDark(context) ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);

  static Color border(BuildContext context) =>
      isDark(context) ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

  static Color textPrimary(BuildContext context) =>
      isDark(context) ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);

  static Color textSecondary(BuildContext context) =>
      isDark(context) ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);

  static Color textMuted(BuildContext context) =>
      isDark(context) ? const Color(0xFF94949E) : const Color(0xFF52525B);

  static Color textForAccent(BuildContext context, Color accent) {
    if (isDark(context)) return accent;
    if (accent == protein || accent == success) return const Color(0xFF047857);
    if (accent == carbs || accent == carbsAmber) return const Color(0xFFB45309);
    if (accent == fat || accent == fatSapphire) return const Color(0xFF0369A1);
    if (accent == water) return const Color(0xFF0E7490);
    if (accent == caloriesFlame) return const Color(0xFFC2410C);
    if (accent == primary ||
        accent == crimson ||
        accent == calories ||
        accent == proteinCoral) {
      return const Color(0xFFB91C1C);
    }
    if (accent == portion || accent == aiAccent) return const Color(0xFF6D28D9);
    return accent;
  }

  static const Color aiAccent = Color(0xFF8B5CF6);
  static Color aiSurface(BuildContext context) =>
      isDark(context) ? const Color(0xFF1E1B2E) : const Color(0xFFF5F3FF);
  static Color aiBorder(BuildContext context) =>
      isDark(context) ? const Color(0xFF3B2F63) : const Color(0xFFDDD6FE);
  static Color aiText(BuildContext context) =>
      isDark(context) ? const Color(0xFFC4B5FD) : const Color(0xFF5B21B6);

  static const Color primary = Color(0xFFEF4444);
  static const Color primaryLight = Color(0xFFEF4444);
  static const Color primaryDark = Color(0xFF991B1B);
  static const Color primaryFill = Color(0xFFB91C1C);
  static const Color crimson = Color(0xFFEF4444);

  static const Color calories = Color(0xFFEF4444);
  static const Color caloriesFlame = Color(0xFFF97316);
  static const Color protein = Color(0xFF10B981);
  static const Color proteinCoral = Color(0xFFEF4444);
  static const Color carbs = Color(0xFFF59E0B);
  static const Color carbsAmber = Color(0xFFEAB308);
  static const Color fat = Color(0xFF0EA5E9);
  static const Color fatSapphire = Color(0xFF3B82F6);
  static const Color water = Color(0xFF06B6D4);
  static const Color success = Color(0xFF10B981);
  static const Color successFill = Color(0xFF047857);
  static const Color aiFill = Color(0xFF6D28D9);
  static const Color portion = Color(0xFF8B5CF6);

  static Color warningText(BuildContext context) =>
      isDark(context) ? const Color(0xFFFCD34D) : const Color(0xFF92400E);

  static List<BoxShadow>? cardShadow(BuildContext context) => isDark(context)
      ? null
      : const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 18,
            offset: Offset(0, 4),
          ),
        ];

  static List<BoxShadow>? dockShadow(BuildContext context) => isDark(context)
      ? null
      : const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ];

  static const double cardRadius = 22.0;
  static const double pillRadius = 32.0;
  static const double iconRadius = 14.0;
}
