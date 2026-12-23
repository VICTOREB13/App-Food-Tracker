import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';

void main() {
  group('Gemini Vision JSON Parsing & Deserialization Tests', () {
    test('MealAnalysisResult deserializa JSON estructurado de Gemini fielmente', () {
      const jsonResponse = '''
      {
        "plato": "Pabellón Criollo",
        "items": [
          {
            "alimento": "Carne mechada",
            "gramos_estimados": 120,
            "calorias": 220,
            "proteinas_g": 32.0,
            "carbohidratos_g": 2.0,
            "grasas_g": 9.5,
            "justificacion_visual": "Porción equivalente a la palma de la mano, con sofrito"
          },
          {
            "alimento": "Arroz blanco cocido",
            "gramos_estimados": 180,
            "calorias": 234,
            "proteinas_g": 4.5,
            "carbohidratos_g": 50.4,
            "grasas_g": 0.6,
            "justificacion_visual": "Volumen de un puño cerrado (~1 taza)"
          },
          {
            "alimento": "Caraotas negras refritas",
            "gramos_estimados": 150,
            "calorias": 195,
            "proteinas_g": 12.0,
            "carbohidratos_g": 30.0,
            "grasas_g": 4.0,
            "justificacion_visual": "Legumbre cocida con sofrito casero"
          },
          {
            "alimento": "Grasa oculta de sofritos",
            "gramos_estimados": 8,
            "calorias": 72,
            "proteinas_g": 0.0,
            "carbohidratos_g": 0.0,
            "grasas_g": 8.0,
            "justificacion_visual": "Regla de 5-10g de aceite incorporado en sofritos"
          }
        ],
        "totales": {
          "calorias": 721.0,
          "proteina_g": 48.5,
          "carbohidratos_g": 82.4,
          "grasas_g": 22.1
        }
      }
      ''';

      final result = MealAnalysisResult.fromJsonString(jsonResponse);
      expect(result.dishName, equals('Pabellón Criollo'));
      expect(result.items.length, equals(4));
      expect(result.totalCalories, equals(721.0));
      expect(result.totalProtein, equals(48.5));
      expect(result.totalCarbs, equals(82.4));
      expect(result.totalFat, equals(22.1));
      expect(result.items.first.name, equals('Carne mechada'));
      expect(result.items.first.visualJustification, contains('palma de la mano'));
    });

    test('MealAnalysisResult suma automáticamente los items si totales no está presente', () {
      const jsonWithoutTotals = '''
      {
        "plato": "Pollo con Ensalada",
        "items": [
          {
            "alimento": "Pechuga a la plancha",
            "gramos_estimados": 100,
            "calorias": 165,
            "proteinas_g": 31.0,
            "carbohidratos_g": 0.0,
            "grasas_g": 3.6
          },
          {
            "alimento": "Ensalada verde con limón",
            "gramos_estimados": 120,
            "calorias": 30,
            "proteinas_g": 1.5,
            "carbohidratos_g": 5.0,
            "grasas_g": 0.5
          }
        ]
      }
      ''';

      final result = MealAnalysisResult.fromJsonString(jsonWithoutTotals);
      expect(result.dishName, equals('Pollo con Ensalada'));
      expect(result.items.length, equals(2));
      expect(result.totalCalories, equals(195.0));
      expect(result.totalProtein, equals(32.5));
      expect(result.totalCarbs, equals(5.0));
      expect(result.totalFat, equals(4.1));
    });

    test('MealAnalysisResult deserializa fielmente cuando Gemini usa claves en español', () {
      const spanishKeysJson = '''
      {
        "nombre": "Ceviche Mixto",
        "ingredientes": [
          {
            "alimento": "Pescado blanco marinado",
            "gramos_estimados": 150,
            "calorias": 140,
            "proteinas_g": 28.0,
            "carbohidratos_g": 1.0,
            "grasas_g": 2.0
          },
          {
            "alimento": "Camote cocido",
            "gramos_estimados": 80,
            "calorias": 70,
            "proteinas_g": 1.5,
            "carbohidratos_g": 16.0,
            "grasas_g": 0.2
          }
        ],
        "totales": {
          "calorias": 210,
          "proteina_g": 29.5,
          "carbohidratos_g": 17.0,
          "grasas_g": 2.2
        }
      }
      ''';

      final result = MealAnalysisResult.fromJsonString(spanishKeysJson);
      expect(result.dishName, equals('Ceviche Mixto'));
      expect(result.items.length, equals(2));
      expect(result.items.first.name, equals('Pescado blanco marinado'));
      expect(result.totalCalories, equals(210.0));
      expect(result.totalProtein, equals(29.5));
    });

    test('MealAnalysisResult maneja markdown code fences y números como strings sin fallar', () {
      const markdownJson = '''```json
      {
        "plato": "Arepa Reina Pepiada",
        "items": [
          {
            "alimento": "Arepa de maíz",
            "gramos_estimados": "120",
            "calorias": "210",
            "proteinas_g": "4.0",
            "carbohidratos_g": "45.0",
            "grasas_g": "1.5"
          }
        ],
        "totales": {
          "calorias": "480",
          "proteinas_g": "24.0",
          "carbohidratos_g": "46.0",
          "grasas_g": "22.0"
        }
      }
      ```''';

      final result = MealAnalysisResult.fromJsonString(markdownJson);
      expect(result.dishName, equals('Arepa Reina Pepiada'));
      expect(result.totalCalories, equals(210.0));
      expect(result.totalProtein, equals(4.0));
      expect(result.items.first.name, equals('Arepa de maíz'));
    });

    test('MealAnalysisResult maneja texto conversacional previo y posterior al bloque markdown', () {
      const conversationalJson = '''
      ¡Hola! He analizado tu foto:
      ```json
      {
        "plato": "Sancocho Criollo",
        "items": [
          {
            "alimento": "Caldo de res con verduras",
            "gramos_estimados": 350,
            "calorias": 280,
            "proteinas_g": 18.0,
            "carbohidratos_g": 35.0,
            "grasas_g": 8.0,
            "justificacion_visual": "Tazón mediano tradicional"
          }
        ],
        "totales": {
          "calorias": 280.0,
          "proteina_g": 18.0,
          "carbohidratos_g": 35.0,
          "grasas_g": 8.0
        }
      }
      ```
      ¡Buen provecho!
      ''';

      final result = MealAnalysisResult.fromJsonString(conversationalJson);
      expect(result.dishName, equals('Sancocho Criollo'));
      expect(result.totalCalories, equals(280.0));
      expect(result.items.length, equals(1));
    });

    test('MealAnalysisResult acota defensivamente valores extremos astronómicos', () {
      const extremeNumbersJson = '''
      {
        "plato": "Festín",
        "items": [
          {
            "alimento": "Carne hipercalórica",
            "gramos_estimados": 99999999,
            "calorias": 99999999,
            "proteinas_g": 99999999,
            "carbohidratos_g": 99999999,
            "grasas_g": 99999999
          }
        ],
        "totales": {
          "calorias": 99999999,
          "proteina_g": 99999999,
          "carbohidratos_g": 99999999,
          "grasas_g": 99999999
        }
      }
      ''';

      final result = MealAnalysisResult.fromJsonString(extremeNumbersJson);
      expect(result.totalCalories, equals(9999.0));
      expect(result.totalProtein, equals(9999.0));
      expect(result.items.first.calories, equals(9999.0));
      expect(result.items.first.estimatedGrams, equals(50000.0));
    });

    test('MealAnalysisResult soporta nombres de claves alternativos (dish, totals, calories)', () {
      const alternateKeysJson = '''
      {
        "dish": "Ensalada César",
        "items": [
          {
            "name": "Pollo",
            "estimated_grams": 100,
            "calories": 160,
            "protein": 30,
            "carbs": 0,
            "fat": 3
          }
        ],
        "totals": {
          "calories": 160,
          "protein": 30,
          "carbs": 0,
          "fat": 3
        }
      }
      ''';

      final result = MealAnalysisResult.fromJsonString(alternateKeysJson);
      expect(result.dishName, equals('Ensalada César'));
      expect(result.totalCalories, equals(160.0));
      expect(result.items.first.name, equals('Pollo'));
    });
  });

  group('Gemini Vision Self-Validation Parsing Tests', () {
    test('MealAnalysisResult deserializa porcentaje_certeza y margen_error_kcal correctamente', () {
      const selfValidationJson = '''
      {
        "plato": "Pollo a la plancha con arroz",
        "porcentaje_certeza": 90,
        "margen_error_kcal": 45,
        "items": [
          {"alimento": "Pollo", "gramos_estimados": 150, "calorias": 220, "proteinas_g": 35, "carbohidratos_g": 0, "grasas_g": 4}
        ],
        "totales": {"calorias": 220, "proteina_g": 35, "carbohidratos_g": 0, "grasas_g": 4}
      }
      ''';

      final result = MealAnalysisResult.fromJsonString(selfValidationJson);
      expect(result.confidencePercentage, equals(90));
      expect(result.calorieErrorMargin, equals(45));

      final map = result.toMap();
      expect(map['porcentaje_certeza'], equals(90));
      expect(map['margen_error_kcal'], equals(45));

      final copied = result.copyWith(confidencePercentage: 95, calorieErrorMargin: 30);
      expect(copied.confidencePercentage, equals(95));
      expect(copied.calorieErrorMargin, equals(30));
    });

    test('MealAnalysisResult deserializa claves alternativas en inglés para métricas de certeza', () {
      const englishMetricsJson = '''
      {
        "plato": "Salmón con espárragos",
        "confidence_percentage": 85,
        "calorie_error_margin": 40,
        "items": [
          {"alimento": "Salmón", "gramos_estimados": 180, "calorias": 360, "proteinas_g": 34, "carbohidratos_g": 0, "grasas_g": 22}
        ],
        "totales": {"calorias": 360, "proteina_g": 34, "carbohidratos_g": 0, "grasas_g": 22}
      }
      ''';

      final result = MealAnalysisResult.fromJsonString(englishMetricsJson);
      expect(result.confidencePercentage, equals(85));
      expect(result.calorieErrorMargin, equals(40));
    });

    test('MealAnalysisResult sanitiza bloques markdown ```json y parsea strings decimales', () {
      const markdownJson = '''
      ```json
      {
        "plato": "Ensalada César",
        "porcentaje_certeza": "88.6%",
        "margen_error_kcal": "±42.5 kcal",
        "items": [
          {"alimento": "Lechuga y pollo", "gramos_estimados": 200, "calorias": 280, "proteinas_g": 25, "carbohidratos_g": 8, "grasas_g": 16}
        ],
        "totales": {"calorias": 280, "proteina_g": 25, "carbohidratos_g": 8, "grasas_g": 16}
      }
      ```
      ''';

      final result = MealAnalysisResult.fromJsonString(markdownJson);
      expect(result.confidencePercentage, equals(89));
      expect(result.calorieErrorMargin, equals(43));
      expect(result.rawJson, isNot(contains('```')));
    });

    test('MealAnalysisResult acota valores fuera de rango defensivamente', () {
      const extremeJson = '''
      {
        "plato": "Plato Extremo",
        "porcentaje_certeza": 150,
        "margen_error_kcal": 5000,
        "items": [],
        "totales": {"calorias": 0, "proteina_g": 0, "carbohidratos_g": 0, "grasas_g": 0}
      }
      ''';

      final result = MealAnalysisResult.fromJsonString(extremeJson);
      expect(result.confidencePercentage, equals(100));
      expect(result.calorieErrorMargin, equals(2000));
    });
  });
}
