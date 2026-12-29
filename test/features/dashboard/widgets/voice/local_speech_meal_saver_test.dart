import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/core/domain/pantry_item.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/local_speech_meal_saver.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';

class _SpyPantryDao extends Fake implements IPantryDao {
  final List<String?> queries = [];
  final List<PantryItem> items;
  _SpyPantryDao(this.items);

  @override
  Future<List<PantryItem>> getPantryItems({
    String? query,
    String? category,
    bool? onlyFavorites,
  }) async {
    queries.add(query);
    if (query == null || query.trim().isEmpty) return items;
    final lower = query.toLowerCase();
    return items
        .where((i) =>
            i.name.toLowerCase().contains(lower) ||
            (i.matchKeywords?.toLowerCase().contains(lower) ?? false))
        .toList();
  }
}

class _StubDatabaseService extends Fake implements DatabaseService {
  @override
  final IPantryDao pantryDao;
  _StubDatabaseService(this.pantryDao);
}

class _SpyFoodEntryController extends FoodEntryController {
  final List<Meal> upserted = [];
  _SpyFoodEntryController() : super();

  @override
  DateTime get selectedDate => DateTime(2026, 12, 29);

  @override
  Future<void> upsertMeal(Meal meal) async => upserted.add(meal);
}

void main() {
  tearDown(() async {
    await getIt.reset();
    FoodEntryController.resetInstance();
  });

  test('queries pantryDao with targeted FTS5 terms instead of full-table scan', () async {
    final dao = _SpyPantryDao([
      PantryItem(
        id: 'p1',
        name: 'Pechuga de Pollo',
        calories: 165,
        protein: 31,
        carbs: 0,
        fat: 3.6,
        servingSize: 100,
        matchKeywords: 'pollo',
      ),
      PantryItem(
        id: 'p2',
        name: 'Arroz Blanco Cocido',
        calories: 130,
        protein: 2.7,
        carbs: 28,
        fat: 0.3,
        servingSize: 100,
        matchKeywords: 'arroz',
      ),
    ]);
    final foodEntry = _SpyFoodEntryController();
    getIt.registerSingleton<DatabaseService>(_StubDatabaseService(dao));
    getIt.registerSingleton<FoodEntryController>(foodEntry);

    final meal = await LocalSpeechMealSaver.tryParseAndSave(
      transcript: 'Comí 200g de pollo y media taza de arroz',
      mealType: 'Almuerzo',
      voiceDictationLabel: 'Voz',
    );

    expect(meal, isNotNull);
    expect(dao.queries, isNotEmpty);
    expect(dao.queries.every((q) => q != null && q.trim().isNotEmpty), isTrue);
    expect(dao.queries, containsAll(['pollo', 'arroz']));
    expect(foodEntry.upserted, hasLength(1));
    expect(foodEntry.upserted.single.calories, equals(460.0));
  });
}
