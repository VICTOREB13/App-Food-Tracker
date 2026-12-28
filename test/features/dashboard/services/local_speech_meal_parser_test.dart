import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/dashboard/services/local_speech_meal_parser.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

void main() {
  final pantry = [
    PantryItem(
      id: 'p1',
      name: 'Pechuga de Pollo',
      calories: 165,
      protein: 31,
      carbs: 0,
      fat: 3.6,
      servingSize: 100,
      matchKeywords: 'pollo, chicken breast',
    ),
    PantryItem(
      id: 'p2',
      name: 'Arroz Blanco Cocido',
      calories: 130,
      protein: 2.7,
      carbs: 28,
      fat: 0.3,
      servingSize: 100,
      matchKeywords: 'arroz, rice',
    ),
    PantryItem(
      id: 'p3',
      name: 'Huevo Entero',
      calories: 72,
      protein: 6.3,
      carbs: 0.4,
      fat: 4.8,
      servingSize: 50,
      matchKeywords: 'huevo, huevos, egg, eggs',
    ),
    PantryItem(
      id: 'p4',
      name: 'Avena en Hojuelas',
      calories: 380,
      protein: 13,
      carbs: 66,
      fat: 7,
      servingSize: 100,
      matchKeywords: 'avena, oats',
    ),
    PantryItem(
      id: 'p5',
      name: 'Queso Blanco',
      calories: 260,
      protein: 18,
      carbs: 2,
      fat: 20,
      servingSize: 100,
      matchKeywords: 'queso, cheese',
    ),
  ];

  group('LocalSpeechMealParser', () {
    test('boundary: empty transcript returns non-confident empty result', () {
      final res = LocalSpeechMealParser.parse(transcript: '   ', pantryItems: pantry);
      expect(res.isConfident, isFalse);
      expect(res.items, isEmpty);
      expect(res.totalCalories, equals(0.0));
    });

    test('happy path: parses ES composite meal with numeric and word quantities', () {
      final res = LocalSpeechMealParser.parse(
        transcript: 'Comí 200g de pollo y media taza de arroz',
        pantryItems: pantry,
      );

      expect(res.isConfident, isTrue);
      expect(res.unmatchedComponents, isEmpty);
      expect(res.items.length, equals(2));
      expect(res.items[0].estimatedGrams, equals(200.0));
      expect(res.items[0].calories, equals(330.0));
      expect(res.items[0].protein, equals(62.0));
      expect(res.items[1].estimatedGrams, equals(100.0));
      expect(res.items[1].calories, equals(130.0));
      expect(res.totalCalories, equals(460.0));
    });

    test('happy path: parses EN word quantities and serving counts', () {
      final res = LocalSpeechMealParser.parse(
        transcript: 'I had two eggs and 100g cheese for breakfast',
        pantryItems: pantry,
      );

      expect(res.isConfident, isTrue);
      expect(res.items.length, equals(2));
      expect(res.items[0].estimatedGrams, equals(100.0));
      expect(res.items[0].calories, equals(144.0));
      expect(res.items[1].estimatedGrams, equals(100.0));
      expect(res.items[1].calories, equals(260.0));
      expect(res.totalCalories, equals(404.0));
    });

    test('edge: word number regex does not strip leading letter of arroz', () {
      final component = LocalSpeechMealParser.parseComponent('arroz');
      expect(component.quantity, equals(1.0));
      expect(component.foodQuery, equals('arroz'));
      expect(component.unit, isNull);
    });

    test('edge: partial pantry match marks result non-confident for LLM fallback', () {
      final res = LocalSpeechMealParser.parse(
        transcript: 'two dragonfruit with cheese',
        pantryItems: pantry,
      );

      expect(res.isConfident, isFalse);
      expect(res.items.length, equals(1));
      expect(res.unmatchedComponents.length, equals(1));
    });

    test('edge: handles unit conversions for kg, oz, tbsp, slice and decimal commas', () {
      final oats = LocalSpeechMealParser.parse(
        transcript: '0,5 kg de avena',
        pantryItems: pantry,
      );
      expect(oats.isConfident, isTrue);
      expect(oats.items.first.estimatedGrams, equals(500.0));

      final cheeseSlice = LocalSpeechMealParser.parseComponent('2 rebanadas de queso');
      expect(cheeseSlice.quantity, equals(2.0));
      expect(cheeseSlice.unit, equals('rebanadas'));
      expect(cheeseSlice.foodQuery, equals('queso'));
    });

    test('edge: empty pantry always falls back as non-confident', () {
      final res = LocalSpeechMealParser.parse(
        transcript: '200g de pollo',
        pantryItems: const [],
      );
      expect(res.isConfident, isFalse);
      expect(res.unmatchedComponents, isNotEmpty);
    });
  });
}
