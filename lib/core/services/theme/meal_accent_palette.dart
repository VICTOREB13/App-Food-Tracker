import 'package:material_ui/material_ui.dart';

class MealAccentStyle {
  final Color accent;
  final Color tint;
  final IconData icon;

  const MealAccentStyle({
    required this.accent,
    required this.tint,
    required this.icon,
  });
}

class MealAccentPalette {
  MealAccentPalette._();

  static const Color breakfast = Color(0xFFF59E0B);
  static const Color lunch = Color(0xFFF97316);
  static const Color dinner = Color(0xFF6366F1);
  static const Color snack = Color(0xFF10B981);
  static const Color water = Color(0xFF06B6D4);

  static MealAccentStyle forMealType(String mealType) {
    final normalized = mealType.trim().toLowerCase();
    switch (normalized) {
      case 'desayuno':
      case 'breakfast':
        return MealAccentStyle(
          accent: breakfast,
          tint: breakfast.withValues(alpha: 0.12),
          icon: Icons.wb_sunny_outlined,
        );
      case 'almuerzo':
      case 'lunch':
        return MealAccentStyle(
          accent: lunch,
          tint: lunch.withValues(alpha: 0.12),
          icon: Icons.restaurant_outlined,
        );
      case 'cena':
      case 'dinner':
        return MealAccentStyle(
          accent: dinner,
          tint: dinner.withValues(alpha: 0.12),
          icon: Icons.nightlight_round_outlined,
        );
      case 'agua':
      case 'water':
        return MealAccentStyle(
          accent: water,
          tint: water.withValues(alpha: 0.12),
          icon: Icons.water_drop_outlined,
        );
      case 'snack':
      case 'merienda':
      default:
        return MealAccentStyle(
          accent: snack,
          tint: snack.withValues(alpha: 0.12),
          icon: Icons.cookie_outlined,
        );
    }
  }
}
