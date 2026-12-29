import 'dart:convert';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/domain/pantry_item.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/dashboard/services/local_speech_meal_parser.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';

/// Attempts Stage-1 offline meal logging from a transcript against SQLite pantry
/// items without invoking any LLM or requiring an API key.
class LocalSpeechMealSaver {
  LocalSpeechMealSaver._();

  static Future<Meal?> tryParseAndSave({
    required String transcript,
    required String mealType,
    required String voiceDictationLabel,
  }) async {
    final trimmed = transcript.trim();
    if (trimmed.isEmpty) return null;

    final pantryItems = await _loadPantrySafely();
    if (pantryItems.isEmpty) return null;

    final parsed = LocalSpeechMealParser.parse(
      transcript: trimmed,
      pantryItems: pantryItems,
    );
    if (!parsed.isConfident) return null;

    final breakdown = json.encode({
      'dishName': parsed.dishName,
      'source': 'local_speech_parser',
      'totalCalories': parsed.totalCalories,
      'totalProtein': parsed.totalProtein,
      'totalCarbs': parsed.totalCarbs,
      'totalFat': parsed.totalFat,
      'items': parsed.items.map((e) => e.toMap()).toList(growable: false),
    });

    final foodEntry = resolveService<FoodEntryController>(() => FoodEntryController.instance);
    final baseMeal = Meal(
      name: parsed.dishName,
      mealType: mealType,
      date: foodEntry.selectedDate,
      calories: parsed.totalCalories,
      protein: parsed.totalProtein,
      carbs: parsed.totalCarbs,
      fat: parsed.totalFat,
      notes: '$voiceDictationLabel: "$trimmed"',
      aiBreakdownJson: breakdown,
    );
    final meal = baseMeal.recalculateFromItems(parsed.items);
    await foodEntry.upsertMeal(meal);
    return meal;
  }

  static Future<List<PantryItem>> _loadPantrySafely() async {
    try {
      return await resolveService<DatabaseService>(() => DatabaseService.instance).pantryDao.getPantryItems();
    } catch (_) {
      return const [];
    }
  }
}
