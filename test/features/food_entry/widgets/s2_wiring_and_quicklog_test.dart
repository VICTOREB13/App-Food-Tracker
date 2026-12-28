import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/meal_template_dao.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/interfaces/meal_template_dao_interface.dart';
import 'package:food_tracker/features/dashboard/widgets/quick_log_chips_strip.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_template.dart';
import 'package:food_tracker/features/food_entry/services/correction_memory_service.dart';
import 'package:food_tracker/features/food_entry/services/quick_log_suggestions_service.dart';
import 'package:food_tracker/features/food_entry/widgets/food_item_editor_dialog.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/features/pantry_inventory/widgets/pantry_item_editor_dialog.dart';

class _StubQuickLogDb extends Fake implements IDatabaseService {
  final Database db;
  late final IMealTemplateDao _templateDao;
  _StubQuickLogDb(this.db) {
    _templateDao = MealTemplateDao(() async => db);
  }
  @override
  Future<Database> get database async => db;
  @override
  IMealTemplateDao get mealTemplateDao => _templateDao;
}

class _FakeCorrectionMemory extends Fake implements CorrectionMemoryService {
  final CorrectionMemoryEntry? entry;
  _FakeCorrectionMemory(this.entry);
  @override
  Future<CorrectionMemoryEntry?> lookupByName(String name) async => entry;
}

Future<Database> _openDb() async {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 8,
      singleInstance: false,
      onCreate: (db, _) => DatabaseSchema.createAllTables(db),
    ),
  );
}

void main() {
  group('S2 Wiring: Pantry OCR Preservation, Scaling, Memory Chip & Quick-Log UI', () {
    tearDown(() {
      DatabaseService.resetInstance();
      CorrectionMemoryService.resetInstance();
    });

    testWidgets('PantryItemEditorDialog preserves all OCR and metadata fields on save', (tester) async {
      final db = await _openDb();
      addTearDown(db.close);
      final mockDb = DatabaseService();
      mockDb.setDatabaseForTesting(db);
      DatabaseService.setMockInstance(mockDb);

      final expiry = DateTime(2027, 6, 15);
      final existing = PantryItem(
        id: 'ocr-1',
        name: 'Cereal Fit',
        brand: 'Kelloggs',
        category: 'Granos',
        servingSize: 40,
        servingUnit: 'g',
        packageWeight: 500,
        calories: 140,
        protein: 4,
        carbs: 28,
        fat: 2,
        fiber: 5.5,
        sodium: 180,
        sugar: 6.2,
        barcode: '7501008012345',
        nutritionLabelImagePath: '/labels/ocr-1.jpg',
        isVerifiedByUser: true,
        matchKeywords: 'cereal,fit,fibra',
        isFavorite: true,
        expirationDate: expiry,
        stockQuantity: 350,
      );

      PantryItem? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async => saved = await showPantryItemEditorDialog(ctx, item: existing),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('pantry_name_input')), 'Cereal Fit Plus');
      await tester.tap(find.byKey(const Key('pantry_save_button')));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.name, equals('Cereal Fit Plus'));
      expect(saved!.fiber, equals(5.5));
      expect(saved!.sodium, equals(180));
      expect(saved!.sugar, equals(6.2));
      expect(saved!.barcode, equals('7501008012345'));
      expect(saved!.matchKeywords, equals('cereal,fit,fibra'));
      expect(saved!.servingUnit, equals('g'));
      expect(saved!.isVerifiedByUser, isTrue);
      expect(saved!.isFavorite, isTrue);
      expect(saved!.expirationDate, equals(expiry));
      expect(saved!.stockQuantity, equals(350));
      expect(saved!.nutritionLabelImagePath, equals('/labels/ocr-1.jpg'));
      await mockDb.closeForTesting();
    });

    testWidgets('FoodItemEditorDialog scales existing item cleanly and shows non-intrusive usual portion chip', (tester) async {
      CorrectionMemoryService.setMockInstance(
        _FakeCorrectionMemory(
          const CorrectionMemoryEntry(
            name: 'Arroz Blanco',
            normalizedKey: 'arroz blanco',
            avgGrams: 150,
            count: 3,
            updatedAtIso: '2026-12-01T10:00:00Z',
          ),
        ),
      );

      final initial = FoodItem(
        id: 'ai-1',
        name: 'Arroz Blanco',
        estimatedGrams: 200,
        calories: 260,
        protein: 5.0,
        carbs: 56.0,
        fat: 0.6,
        fiber: 1.0,
        sodium: 4.0,
        sugar: 0.2,
      );

      FoodItem? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async => saved = await showFoodItemEditorDialog(ctx, initialItem: initial),
                child: const Text('Edit'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      // Grams must NOT be silently overwritten; chip is offered for 1-tap apply.
      expect(find.text('200'), findsOneWidget);
      expect(find.byKey(const Key('usual_portion_chip')), findsOneWidget);

      await tester.tap(find.byKey(const Key('usual_portion_chip')));
      await tester.pumpAndSettle();

      expect(find.text('150'), findsOneWidget);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.estimatedGrams, equals(150.0));
      expect(saved!.calories, equals(195.0));
      expect(saved!.protein, closeTo(3.8, 0.1));
      expect(saved!.carbs, closeTo(42.0, 0.1));
      expect(saved!.fiber, closeTo(0.75, 0.01));
    });

    test('QuickLogSuggestionsService loads saved templates and frequent meals (>=2x)', () async {
      final db = await _openDb();
      addTearDown(db.close);
      final svc = QuickLogSuggestionsService(databaseService: _StubQuickLogDb(db));
      await svc.saveTemplate(MealTemplate(
        id: 'tpl-1',
        name: 'Shake Proteico',
        mealType: 'Snack',
        calories: 220,
        protein: 30,
        carbs: 15,
        fat: 4,
        items: const [],
      ));
      for (var i = 0; i < 2; i++) {
        await db.insert('meals', {
          'id': 'm-freq-$i',
          'name': 'Café con leche',
          'meal_type': 'Desayuno',
          'date': '2026-12-0${i + 1}T08:00:00.000',
          'calories': 90.0,
          'protein': 5.0,
          'carbs': 8.0,
          'fat': 4.0,
        });
      }
      await db.insert('meals', {
        'id': 'm-once',
        'name': 'Comida única',
        'meal_type': 'Cena',
        'date': '2026-12-05T20:00:00.000',
        'calories': 500.0,
        'protein': 30.0,
        'carbs': 50.0,
        'fat': 15.0,
      });

      final loaded = await svc.load();
      expect(loaded.templates.single.name, equals('Shake Proteico'));
      expect(loaded.frequentMeals.single.name, equals('Café con leche'));
      expect(loaded.frequentMeals.single.frequency, equals(2));
    });

    testWidgets('QuickLogChipsStrip renders chips and fires selection callbacks', (tester) async {
      MealTemplate? pickedTemplate;
      FrequentMealSummary? pickedFrequent;
      final tpl = MealTemplate(name: 'Avena Fit', mealType: 'Desayuno', calories: 340, protein: 20, carbs: 45, fat: 8, items: const []);
      const freq = FrequentMealSummary(name: 'Huevo Duro', mealType: 'Snack', calories: 150, protein: 12, carbs: 1, fat: 10, frequency: 3);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuickLogChipsStrip(
              suggestions: QuickLogSuggestions(templates: [tpl], frequentMeals: const [freq]),
              onSelectTemplate: (t) => pickedTemplate = t,
              onSelectFrequent: (f) => pickedFrequent = f,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Avena Fit · 340'));
      await tester.tap(find.text('Huevo Duro · 150'));
      expect(pickedTemplate?.name, equals('Avena Fit'));
      expect(pickedFrequent?.name, equals('Huevo Duro'));
    });
  });
}
