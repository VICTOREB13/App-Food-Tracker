import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/nutrition/nutrition_label_text_parser.dart';

void main() {
  group('NutritionLabelTextParser', () {
    test('boundary: empty OCR text returns missing core fields', () {
      final res = NutritionLabelTextParser.parse('   ');
      expect(res.isConfident, isFalse);
      expect(res.hasCoreMacros, isFalse);
      expect(res.item, isNull);
      expect(res.missingFields, containsAll(['calories', 'protein', 'carbs', 'fat']));
    });

    test('boundary: incomplete label missing fat marks non-confident', () {
      const ocr = '''
Información Nutricional
Porción: 100 g
Calorías: 200 kcal
Proteínas: 10 g
Carbohidratos: 30 g
''';
      final res = NutritionLabelTextParser.parse(ocr);
      expect(res.hasCoreMacros, isFalse);
      expect(res.isConfident, isFalse);
      expect(res.missingFields, equals(['fat']));
    });

    test('happy path: parses Spanish label passing Atwater 4-4-9 check', () {
      const ocr = '''
Información Nutricional
Avena Integral
Porción: 40 g
Valor energético: 628 kJ / 150 kcal
Proteínas: 5 g
Carbohidratos totales: 27 g
Fibra dietaria: 4 g
Azúcares totales: 1 g
Grasa total: 2,5 g
Grasa saturada: 0,5 g
Sodio: 5 mg
''';
      final res = NutritionLabelTextParser.parse(ocr, brandHint: 'Quaker');
      expect(res.hasCoreMacros, isTrue);
      expect(res.atwaterPassed, isTrue);
      expect(res.isConfident, isTrue);
      final item = res.item!;
      expect(item.name, equals('Avena Integral'));
      expect(item.brand, equals('Quaker'));
      expect(item.servingSize, equals(40.0));
      expect(item.servingUnit, equals('g'));
      expect(item.calories, equals(150.0));
      expect(item.protein, equals(5.0));
      expect(item.carbs, equals(27.0));
      expect(item.fat, equals(2.5));
      expect(item.fiber, equals(4.0));
      expect(item.sugar, equals(1.0));
      expect(item.sodium, equals(5.0));
    });

    test('happy path: parses English label and converts sodium grams to mg', () {
      const ocr = '''
Nutrition Facts
Greek Yogurt Plain
Serving size: 150 g
Calories 120
Total Fat 4 g
Total Carbohydrate 6 g
Dietary Fiber 0 g
Total Sugars 4 g
Protein 15 g
Sodium 0.065 g
''';
      final res = NutritionLabelTextParser.parse(ocr);
      expect(res.isConfident, isTrue);
      final item = res.item!;
      expect(item.name, equals('Greek Yogurt Plain'));
      expect(item.servingSize, equals(150.0));
      expect(item.calories, equals(120.0));
      expect(item.protein, equals(15.0));
      expect(item.carbs, equals(6.0));
      expect(item.fat, equals(4.0));
      expect(item.sodium, equals(65.0));
    });

    test('edge: fails Atwater validation when calories contradict macros', () {
      const ocr = '''
Nutrition Facts
Corrupted Scan Item
Calories: 500
Protein: 2 g
Total Carbohydrate: 5 g
Total Fat: 1 g
''';
      final res = NutritionLabelTextParser.parse(ocr);
      expect(res.hasCoreMacros, isTrue);
      expect(res.atwaterPassed, isFalse);
      expect(res.isConfident, isFalse);
      expect(res.item, isNotNull);
    });

    test('edge: saturated fat listed before total fat does not shadow total fat', () {
      const ocr = '''
Información Nutricional
Snack Mix
Porción: 30 g
Calorías: 160 kcal
Grasas saturadas: 1 g
Grasas totales: 8 g
Carbohidratos: 18 g
Proteínas: 4 g
''';
      final res = NutritionLabelTextParser.parse(ocr);
      expect(res.isConfident, isTrue);
      expect(res.item!.fat, equals(8.0));
    });
  });
}
