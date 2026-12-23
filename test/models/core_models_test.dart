import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/models/model_sanitizer.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';

void main() {
  group('FoodItem Model Tests', () {
    test('Serialización JSON y deserialización son fieles', () {
      final item = FoodItem(
        id: 'item-uuid-1',
        name: 'Aguacate Hass',
        estimatedGrams: 80,
        calories: 128,
        protein: 1.6,
        carbs: 6.8,
        fat: 11.7,
        visualJustification: 'Aproximadamente medio aguacate mediano',
      );

      final jsonMap = item.toJson();
      expect(jsonMap['alimento'], equals('Aguacate Hass'));
      expect(jsonMap['gramos_estimados'], equals(80.0));
      expect(jsonMap['calorias'], equals(128.0));
      expect(jsonMap['justificacion_visual'], equals('Aproximadamente medio aguacate mediano'));

      final restored = FoodItem.fromJson(jsonMap);
      expect(restored.id, equals(item.id));
      expect(restored.name, equals(item.name));
      expect(restored.calories, equals(item.calories));
      expect(restored.visualJustification, equals(item.visualJustification));
    });

    test('Límites defensivos en gramos y macros', () {
      final item = FoodItem(
        name: 'Queso',
        estimatedGrams: -100,
        calories: -50,
        protein: 999999,
      );

      expect(item.estimatedGrams, equals(0.0));
      expect(item.calories, equals(0.0));
      expect(item.protein, equals(9999.0));
    });

    test('copyWith con Sentinel borra justificacion_visual con null', () {
      final item = FoodItem(
        name: 'Plátano maduro',
        visualJustification: 'Un tercio de plátano frito',
      );

      final updated = item.copyWith(visualJustification: null);
      expect(updated.visualJustification, isNull);
      expect(updated.name, equals('Plátano maduro'));

      final unchanged = item.copyWith(name: 'Plátano verde');
      expect(unchanged.name, equals('Plátano verde'));
      expect(unchanged.visualJustification, equals('Un tercio de plátano frito'));
    });

    test('Manejo de micronutrientes (fiber, sodium, sugar) y toMap/fromMap', () {
      final item = FoodItem(
        name: 'Avena con manzana',
        fiber: 5.4,
        sodium: 120.0,
        sugar: 8.2,
      );

      expect(item.fiber, equals(5.4));
      expect(item.sodium, equals(120.0));
      expect(item.sugar, equals(8.2));

      final map = item.toMap();
      expect(map['fiber'], equals(5.4));
      expect(map['sodium'], equals(120.0));
      expect(map['sugar'], equals(8.2));

      final restored = FoodItem.fromMap(map);
      expect(restored.fiber, equals(5.4));
      expect(restored.sodium, equals(120.0));
      expect(restored.sugar, equals(8.2));
    });
  });

  group('Meal Self-Validation Metrics Tests', () {
    test('extracts confidencePercentage and calorieErrorMargin from aiBreakdownJson', () {
      final meal = Meal(
        name: 'Arepa Reina Pepiada',
        aiBreakdownJson: json.encode({
          'plato': 'Arepa Reina Pepiada',
          'porcentaje_certeza': 88,
          'margen_error_kcal': 55,
          'items': [
            {'alimento': 'Arepa', 'gramos_estimados': 120, 'calorias': 260, 'proteinas_g': 5, 'carbohidratos_g': 45, 'grasas_g': 2}
          ],
          'totales': {'calorias': 260, 'proteina_g': 5, 'carbohidratos_g': 45, 'grasas_g': 2}
        }),
      );

      expect(meal.confidencePercentage, equals(88));
      expect(meal.calorieErrorMargin, equals(55));
    });

    test('returns null when aiBreakdownJson is null or lacks metrics', () {
      final mealNoJson = Meal(name: 'Café solo');
      expect(mealNoJson.confidencePercentage, isNull);
      expect(mealNoJson.calorieErrorMargin, isNull);

      final mealEmptyJson = Meal(
        name: 'Café con leche',
        aiBreakdownJson: '{"plato": "Café", "items": []}',
      );
      expect(mealEmptyJson.confidencePercentage, isNull);
      expect(mealEmptyJson.calorieErrorMargin, isNull);
    });

    test('recalculateFromItems preserves confidencePercentage and calorieErrorMargin', () {
      final initialMeal = Meal(
        name: 'Tazón de Avena',
        aiBreakdownJson: json.encode({
          'plato': 'Tazón de Avena',
          'porcentaje_certeza': 94,
          'margen_error_kcal': 30,
          'items': [
            {'alimento': 'Avena en hojuelas', 'gramos_estimados': 50, 'calorias': 180, 'proteinas_g': 6, 'carbohidratos_g': 32, 'grasas_g': 3}
          ],
          'totales': {'calorias': 180, 'proteina_g': 6, 'carbohidratos_g': 32, 'grasas_g': 3}
        }),
      );

      expect(initialMeal.confidencePercentage, equals(94));
      expect(initialMeal.calorieErrorMargin, equals(30));

      final updatedItems = [
        FoodItem(name: 'Avena cocida', estimatedGrams: 150, calories: 150, protein: 5, carbs: 28, fat: 2),
        FoodItem(name: 'Plátano', estimatedGrams: 80, calories: 72, protein: 1, carbs: 18, fat: 0),
      ];

      final recalculated = initialMeal.recalculateFromItems(updatedItems);
      expect(recalculated.calories, equals(222.0));
      expect(recalculated.confidencePercentage, equals(94));
      expect(recalculated.calorieErrorMargin, equals(30));

      final decoded = json.decode(recalculated.aiBreakdownJson!);
      expect(decoded['porcentaje_certeza'], equals(94));
      expect(decoded['margen_error_kcal'], equals(30));
    });

    test('parses string numbers defensivamente in aiBreakdownJson', () {
      final meal = Meal(
        name: 'Plato Mixto',
        aiBreakdownJson: '{"porcentaje_certeza": "91", "margen_error_kcal": "±42"}',
      );
      expect(meal.confidencePercentage, equals(91));
      expect(meal.calorieErrorMargin, equals(42));
    });

    test('parses decimal strings accurately without digit concatenation', () {
      final meal = Meal(
        name: 'Plato Decimal',
        aiBreakdownJson: '{"porcentaje_certeza": "92.4%", "margen_error_kcal": "±45.5 kcal"}',
      );
      expect(meal.confidencePercentage, equals(92));
      expect(meal.calorieErrorMargin, equals(46));
    });

    test('extracts metrics and recalculateFromItems safely when aiBreakdownJson has markdown code fences', () {
      const fencedJson = '''
      ```json
      {
        "plato": "Pollo al Horno",
        "porcentaje_certeza": 89,
        "margen_error_kcal": 38,
        "items": [
          {"alimento": "Pechuga", "gramos_estimados": 150, "calorias": 240, "proteinas_g": 38, "carbohidratos_g": 0, "grasas_g": 5}
        ],
        "totales": {"calorias": 240, "proteina_g": 38, "carbohidratos_g": 0, "grasas_g": 5}
      }
      ```
      ''';

      final meal = Meal(name: 'Pollo al Horno', aiBreakdownJson: fencedJson);
      expect(meal.confidencePercentage, equals(89));
      expect(meal.calorieErrorMargin, equals(38));

      final updated = meal.recalculateFromItems([
        FoodItem(name: 'Pechuga', estimatedGrams: 200, calories: 320, protein: 50, carbs: 0, fat: 6),
      ]);
      expect(updated.confidencePercentage, equals(89));
      expect(updated.calorieErrorMargin, equals(38));
      final decoded = json.decode(updated.aiBreakdownJson!);
      expect(decoded['porcentaje_certeza'], equals(89));
      expect(decoded['margen_error_kcal'], equals(38));
    });
  });

  group('ModelSanitizer Unit Tests', () {
    group('clampDouble', () {
      test('acota números astronómicos al máximo permitido (9999.0)', () {
        final clamped = ModelSanitizer.clampDouble(99999999);
        expect(clamped, equals(9999.0));
      });

      test('acota valores negativos al mínimo permitido (0.0)', () {
        final clamped = ModelSanitizer.clampDouble(-150.5);
        expect(clamped, equals(0.0));
      });

      test('parsea números válidos provistos como cadenas de texto', () {
        final clamped = ModelSanitizer.clampDouble('250.75');
        expect(clamped, equals(250.75));
      });

      test('devuelve el mínimo defensivo ante valores nulos o inválidos', () {
        expect(ModelSanitizer.clampDouble(null), equals(0.0));
        expect(ModelSanitizer.clampDouble('no-es-numero'), equals(0.0));
        expect(ModelSanitizer.clampDouble(double.nan), equals(0.0));
      });

      test('respeta rangos personalizados (ej. metas diarias)', () {
        expect(ModelSanitizer.clampDouble(250, min: 500, max: 10000), equals(500.0));
        expect(ModelSanitizer.clampDouble(25000, min: 500, max: 10000), equals(10000.0));
        expect(ModelSanitizer.clampDouble(2200, min: 500, max: 10000), equals(2200.0));
      });
    });

    group('truncate & truncateNullable', () {
      test('trunca cadenas que exceden el tamaño máximo permitido', () {
        final veryLongName = 'A' * 300;
        final truncated = ModelSanitizer.truncate(veryLongName, 255);
        expect(truncated.length, equals(255));
      });

      test('devuelve fallback cuando la cadena es nula o vacía', () {
        expect(ModelSanitizer.truncate(null, 100, fallback: 'Fallback'), equals('Fallback'));
        expect(ModelSanitizer.truncate('   ', 100, fallback: 'Fallback'), equals('Fallback'));
      });

      test('truncateNullable preserva null ante vacíos o nulos', () {
        expect(ModelSanitizer.truncateNullable(null, 100), isNull);
        expect(ModelSanitizer.truncateNullable('   ', 100), isNull);
        expect(ModelSanitizer.truncateNullable('Hola', 100), equals('Hola'));
      });
    });

    group('parseDate & formatIsoDate', () {
      test('parsea correctamente cadenas ISO 8601', () {
        final parsed = ModelSanitizer.parseDate('2026-09-06T12:00:00.000');
        expect(parsed.year, equals(2026));
        expect(parsed.month, equals(9));
        expect(parsed.day, equals(6));
      });

      test('devuelve fallback ante cadenas corruptas o nulas', () {
        final fallback = DateTime(2026, 1, 1);
        expect(ModelSanitizer.parseDate('corrupt-date', fallback: fallback), equals(fallback));
        expect(ModelSanitizer.parseDate(null, fallback: fallback), equals(fallback));
      });

      test('formatIsoDate serializa DateTime a cadena ISO estándar', () {
        final date = DateTime(2026, 9, 6, 15, 30);
        expect(ModelSanitizer.formatIsoDate(date), contains('2026-09-06T15:30'));
      });
    });
  });

  group('WeightLog Model Tests', () {
    test('toMap y fromMap preservan todos los campos fielmente', () {
      final now = DateTime(2026, 9, 7, 10, 15);
      final log = WeightLog(
        id: 'weight-uuid-101',
        date: now,
        weight: 78.4,
        notes: 'Pesaje en ayunas tras cardio matutino',
      );

      final map = log.toMap();
      expect(map['id'], equals('weight-uuid-101'));
      expect(map['date'], equals(now.toIso8601String()));
      expect(map['weight'], equals(78.4));
      expect(map['notes'], equals('Pesaje en ayunas tras cardio matutino'));

      final restored = WeightLog.fromMap(map);
      expect(restored, equals(log));
      expect(restored.id, equals(log.id));
      expect(restored.date, equals(log.date));
      expect(restored.weight, equals(log.weight));
      expect(restored.notes, equals(log.notes));
    });

    test('toSqliteMap y fromSqliteMap serializan y deserializan correctamente', () {
      final date = DateTime(2026, 9, 7, 7, 30);
      final log = WeightLog(
        id: 'sqlite-log-1',
        date: date,
        weight: 81.2,
        notes: 'Registro SQLite',
      );

      final sqliteMap = log.toSqliteMap();
      final restored = WeightLog.fromSqliteMap(sqliteMap);

      expect(restored, equals(log));
      expect(restored.weight, equals(81.2));
    });

    test('toJson y fromJson son compatibles con BackupService', () {
      final log = WeightLog(
        id: 'json-log-1',
        date: DateTime(2026, 9, 7, 8, 0),
        weight: 75.0,
      );

      final jsonMap = log.toJson();
      final restored = WeightLog.fromJson(jsonMap);

      expect(restored.id, equals('json-log-1'));
      expect(restored.weight, equals(75.0));
      expect(restored.notes, isNull);
    });

    test('Límites defensivos se aplican a pesos inválidos y notas desmedidas', () {
      final superLongNotes = 'W' * 3000;
      final negativeLog = WeightLog(
        weight: -15.0,
        notes: superLongNotes,
      );

      expect(negativeLog.weight, equals(0.1));
      expect(negativeLog.notes!.length, equals(2000));
      expect(negativeLog.id, isNotEmpty);

      final excessiveLog = WeightLog(weight: 999.0);
      expect(excessiveLog.weight, equals(500.0));
    });

    test('copyWith con Sentinel borra notas al pasar null explícito', () {
      final log = WeightLog(
        id: 'wl-1',
        weight: 80.0,
        notes: 'Nota existente',
      );

      // Explicit null clears notes
      final cleared = log.copyWith(notes: null);
      expect(cleared.notes, isNull);
      expect(cleared.weight, equals(80.0));

      // Omitting notes keeps existing note
      final updatedWeight = log.copyWith(weight: 79.2);
      expect(updatedWeight.weight, equals(79.2));
      expect(updatedWeight.notes, equals('Nota existente'));

      // New note replaces existing note
      final newNotes = log.copyWith(notes: 'Nueva nota');
      expect(newNotes.notes, equals('Nueva nota'));
    });

    test('Igualdad y hashCode respetan los valores de los campos', () {
      final date = DateTime(2026, 9, 7, 8, 0);
      final logA = WeightLog(id: 'w1', date: date, weight: 70.0, notes: 'A');
      final logB = WeightLog(id: 'w1', date: date, weight: 70.0, notes: 'A');
      final logC = WeightLog(id: 'w2', date: date, weight: 70.0, notes: 'A');

      expect(logA, equals(logB));
      expect(logA.hashCode, equals(logB.hashCode));
      expect(logA == logC, isFalse);
    });
  });
}
