import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/features/food_entry/models/meal_template.dart';

/// Lightweight frequent meal summary aggregated directly in SQLite (0 tokens).
@immutable
class FrequentMealSummary {
  final String name;
  final String mealType;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;
  final double fiber;
  final double sodium;
  final double sugar;
  final int frequency;

  const FrequentMealSummary({
    required this.name,
    required this.mealType,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.fiber = 0.0,
    this.sodium = 0.0,
    this.sugar = 0.0,
    required this.frequency,
  });
}

/// Snapshot of local-only quick-log options: saved templates + frequent meals.
@immutable
class QuickLogSuggestions {
  final List<MealTemplate> templates;
  final List<FrequentMealSummary> frequentMeals;

  const QuickLogSuggestions({
    this.templates = const [],
    this.frequentMeals = const [],
  });

  bool get isEmpty => templates.isEmpty && frequentMeals.isEmpty;
}

/// Local SQLite loader for reusable meal templates and frequent meals (<2 ms / 0 tokens).
class QuickLogSuggestionsService {
  static QuickLogSuggestionsService _instance = QuickLogSuggestionsService();
  static QuickLogSuggestionsService get instance => _instance;

  final IDatabaseService _dbService;

  QuickLogSuggestionsService({IDatabaseService? databaseService})
      : _dbService = databaseService ?? resolveService<IDatabaseService>(() => DatabaseService.instance);

  @visibleForTesting
  static void setMockInstance(QuickLogSuggestionsService mock) => _instance = mock;
  @visibleForTesting
  static void resetInstance() => _instance = QuickLogSuggestionsService();

  Future<QuickLogSuggestions> load({int limit = 6}) async {
    try {
      final templates = await _dbService.mealTemplateDao.getAllTemplates();
      final db = await _dbService.database;
      final rows = await db.rawQuery(
        '''SELECT name, meal_type,
             AVG(calories) AS avg_cal,
             AVG(protein) AS avg_prot,
             AVG(carbs) AS avg_carbs,
             AVG(fat) AS avg_fat,
             AVG(COALESCE(fiber, 0.0)) AS avg_fiber,
             AVG(COALESCE(sodium, 0.0)) AS avg_sodium,
             AVG(COALESCE(sugar, 0.0)) AS avg_sugar,
             COUNT(*) AS freq
           FROM meals
           WHERE TRIM(name) != ''
           GROUP BY LOWER(TRIM(name)), meal_type
           HAVING COUNT(*) >= 2
           ORDER BY freq DESC, MAX(date) DESC
           LIMIT ?''',
        [limit],
      );
      final frequent = rows
          .map(
            (r) => FrequentMealSummary(
              name: r['name']?.toString() ?? '',
              mealType: r['meal_type']?.toString() ?? 'Snack',
              calories: (r['avg_cal'] as num?)?.toDouble() ?? 0.0,
              protein: (r['avg_prot'] as num?)?.toDouble() ?? 0.0,
              carbs: (r['avg_carbs'] as num?)?.toDouble() ?? 0.0,
              fat: (r['avg_fat'] as num?)?.toDouble() ?? 0.0,
              fiber: (r['avg_fiber'] as num?)?.toDouble() ?? 0.0,
              sodium: (r['avg_sodium'] as num?)?.toDouble() ?? 0.0,
              sugar: (r['avg_sugar'] as num?)?.toDouble() ?? 0.0,
              frequency: (r['freq'] as num?)?.toInt() ?? 0,
            ),
          )
          .where((m) => m.name.isNotEmpty)
          .toList(growable: false);

      return QuickLogSuggestions(
        templates: templates.take(limit).toList(growable: false),
        frequentMeals: frequent,
      );
    } catch (_) {
      return const QuickLogSuggestions();
    }
  }

  /// Saves a quick-log entry as a reusable `meal_templates` row.
  Future<void> saveTemplate(MealTemplate template) =>
      _dbService.mealTemplateDao.insertTemplate(template);
}
