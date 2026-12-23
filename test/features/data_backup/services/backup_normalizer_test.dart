import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/data_backup/services/backup_normalizer.dart';
import 'package:food_tracker/features/fasting_tracker/models/fasting_log.dart';
import 'package:food_tracker/features/food_entry/models/calibrated_dishware.dart';
import 'package:food_tracker/features/food_entry/models/meal_template.dart';

void main() {
  group('BackupNormalizer Tests', () {
    test('raw array wrapping: envuelve lista directa de comidas en {"meals": [...]}', () {
      final rawList = [
        {
          'id': 'm1',
          'nombre': 'Desayuno Clásico',
          'tipo_comida': 'Desayuno',
          'calorias': 350.0,
          'proteinas': 20.0,
          'carbos': 40.0,
          'grasa': 10.0,
        },
        {
          'id': 'm2',
          'nombre': 'Almuerzo Rápido',
          'calorias': 500.0,
        }
      ];

      final normalized =
          BackupNormalizer.decodeAndNormalize(json.encode(rawList));

      expect(normalized['meals'], isA<List>());
      final meals = normalized['meals'] as List;
      expect(meals.length, equals(2));
      expect(meals[0]['name'], equals('Desayuno Clásico'));
      expect(meals[0]['meal_type'], equals('Desayuno'));
      expect(meals[0]['calories'], equals(350.0));
      expect(meals[0]['protein'], equals(20.0));
      expect(meals[1]['name'], equals('Almuerzo Rápido'));
      expect(meals[1]['calories'], equals(500.0));
      expect(normalized['pantry_items'], isEmpty);
      expect(normalized['weight_logs'], isEmpty);
      expect(normalized['user_profile'], isNull);
    });

    test('traducción de claves raíz y de campos en español', () {
      final spanishPayload = {
        'comidas': [
          {
            'id': 'c1',
            'nombre': 'Arepa Reina Pepiada',
            'tipo': 'Cena',
            'calorias': 450.0,
            'proteina': 25.0,
            'carbohidratos': 35.0,
            'grasas': 18.0,
            'fibra': 5.0,
            'sodio': 420.0,
            'azucar': 2.0,
            'notas': 'Cena ligera',
          }
        ],
        'despensa': [
          {
            'id': 'd1',
            'nombre': 'Avena en Hojuelas',
            'marca': 'Quaker',
            'categoria': 'Cereales',
            'calorias': 380.0,
            'proteinas': 14.0,
            'carbos': 65.0,
            'grasas': 7.0,
            'porcion': 40.0,
            'unidad': 'g',
            'peso_neto': 500.0,
            'favorito': 1,
          }
        ],
        'pesos': [
          {
            'id': 'w1',
            'fecha': '2026-10-04T07:00:00.000',
            'peso': 76.8,
            'notas': 'En ayunas',
          }
        ],
        'perfil': {
          'nombre': 'Victor',
          'edad': 29,
          'genero': 'male',
          'altura': 178.0,
          'peso': 76.8,
          'nivel_actividad': 'moderate',
          'meta': 'fat_loss',
          'pasos_estimados': 10000,
          'tmb': 1750.0,
          'tdee': 2700.0,
          'calorias_objetivo': 2200.0,
          'proteina_objetivo': 160.0,
          'carbos_objetivo': 240.0,
          'grasa_objetivo': 60.0,
        }
      };

      final normalized =
          BackupNormalizer.decodeAndNormalize(json.encode(spanishPayload));

      expect(normalized['meals'], isNotEmpty);
      final meal = (normalized['meals'] as List).first as Map<String, dynamic>;
      expect(meal['name'], equals('Arepa Reina Pepiada'));
      expect(meal['meal_type'], equals('Cena'));
      expect(meal['calories'], equals(450.0));
      expect(meal['protein'], equals(25.0));

      expect(normalized['pantry_items'], isNotEmpty);
      final pantry =
          (normalized['pantry_items'] as List).first as Map<String, dynamic>;
      expect(pantry['name'], equals('Avena en Hojuelas'));
      expect(pantry['brand'], equals('Quaker'));
      expect(pantry['serving_size'], equals(40.0));
      expect(pantry['package_weight'], equals(500.0));
      expect(pantry['is_favorite'], equals(1));

      expect(normalized['weight_logs'], isNotEmpty);
      final weight =
          (normalized['weight_logs'] as List).first as Map<String, dynamic>;
      expect(weight['weight'], equals(76.8));
      expect(weight['notes'], equals('En ayunas'));

      expect(normalized['user_profile'], isNotNull);
      final profile = normalized['user_profile'] as Map<String, dynamic>;
      expect(profile['name'], equals('Victor'));
      expect(profile['age'], equals(29));
      expect(profile['target_calories'], equals(2200.0));
    });

    test('preserva respaldos modernos con formato canónico en inglés', () {
      final modernPayload = {
        'app': 'Victor Engineer Food Tracker',
        'version': '2.0.0',
        'schema_version': 2,
        'meals': [
          {'id': 'm1', 'name': 'Lunch', 'calories': 600.0}
        ],
        'pantry_items': [
          {'id': 'p1', 'name': 'Rice', 'calories': 360.0, 'package_weight': 1000.0}
        ],
        'weight_logs': [
          {'id': 'w1', 'weight': 75.5}
        ],
        'user_profile': {
          'name': 'Victor',
          'age': 28,
        }
      };

      final normalized =
          BackupNormalizer.decodeAndNormalize(json.encode(modernPayload));
      expect(normalized['app'], equals('Victor Engineer Food Tracker'));
      expect((normalized['meals'] as List).length, equals(1));
      expect((normalized['pantry_items'] as List).length, equals(1));
      expect((normalized['pantry_items'] as List).first['package_weight'],
          equals(1000.0));
    });

    test(
        'arroja FormatException ante JSON corrupto, tipos inválidos o lista no-mapa',
        () {
      expect(
        () => BackupNormalizer.decodeAndNormalize('{invalid_json: true}'),
        throwsA(isA<FormatException>()),
      );

      expect(
        () => BackupNormalizer.decodeAndNormalize('12345'),
        throwsA(isA<FormatException>()),
      );

      expect(
        () => BackupNormalizer.decodeAndNormalize('"solo un string"'),
        throwsA(isA<FormatException>()),
      );

      expect(
        () => BackupNormalizer.decodeAndNormalize('["no", "es", "un", "mapa"]'),
        throwsA(isA<FormatException>()),
      );

      expect(
        () => BackupNormalizer.decodeAndNormalize('[1, 2, 3]'),
        throwsA(isA<FormatException>()),
      );
    });

    test('decodeAndNormalizeAsync ejecuta exitosamente en Isolate secundario',
        () async {
      final payload = json.encode({
        'comidas': [
          {'nombre': 'Comida Isolate', 'calorias': 300.0}
        ]
      });

      final result = await BackupNormalizer.decodeAndNormalizeAsync(payload);
      expect(result['meals'], isNotEmpty);
      expect((result['meals'] as List).first['name'], equals('Comida Isolate'));
    });

    test('tolerancia y defaults para campos faltantes sin arrojar FormatException',
        () {
      final partialPayload = {
        'comidas': [
          {'id': 'c_parcial'}
        ]
      };

      final normalized =
          BackupNormalizer.decodeAndNormalize(json.encode(partialPayload));
      final meal = (normalized['meals'] as List).first as Map<String, dynamic>;
      expect(meal['id'], equals('c_parcial'));
      expect(meal['name'], equals('Comida'));
      expect(meal['calories'], equals(0.0));
      expect(meal['meal_type'], equals('Almuerzo'));
    });

    test('recupera exitosamente comidas válidas de JSON truncado con string sin terminar', () {
      const truncatedJson = '''
{
  "app": "Victor Engineer Food Tracker",
  "version": "2.0.0",
  "meals": [
    {
      "id": "m1",
      "name": "Comida Completa",
      "calories": 450.0,
      "protein": 30.0
    },
    {
      "id": "m2",
      "name": "Huevo Frito con Arepa",
      "meal_type": "Desayuno",
      "calories": 350.0,
      "protein": 18.0,
      "notes": "Ingredientes: Huevo frito entero
''';

      final normalized = BackupNormalizer.decodeAndNormalize(truncatedJson);
      expect(normalized['meals'], isA<List>());
      final meals = normalized['meals'] as List;
      expect(meals.length, equals(2));
      expect(meals[0]['name'], equals('Comida Completa'));
      expect(meals[0]['calories'], equals(450.0));
      expect(meals[1]['name'], equals('Huevo Frito con Arepa'));
      expect(meals[1]['meal_type'], equals('Desayuno'));
      expect(meals[1]['calories'], equals(350.0));
      expect(meals[1]['protein'], equals(18.0));
      expect(meals[1]['notes'], startsWith('Ingredientes: Huevo frito entero'));
    });

    test('recupera JSON truncado en separador pendiente o clave incompleta', () {
      const danglingColonJson = '{"meals": [{"name": "Avena", "calories": 200.0, "notes": ';
      final normalized1 = BackupNormalizer.decodeAndNormalize(danglingColonJson);
      expect((normalized1['meals'] as List).first['name'], equals('Avena'));

      const danglingCommaJson = '{"meals": [{"name": "Avena", "calories": 200.0}, ';
      final normalized2 = BackupNormalizer.decodeAndNormalize(danglingCommaJson);
      expect((normalized2['meals'] as List).first['name'], equals('Avena'));
    });

    test('normaliza meal_images (EN/ES/camelCase) y distingue presencia vs omisión v1/v2', () {
      final v1 = BackupNormalizer.decodeAndNormalize('[{"name": "Pan"}]');
      expect(v1.containsKey('meal_images'), isFalse);

      final v2 = BackupNormalizer.decodeAndNormalize('{"meals": [{"name": "Pan"}]}');
      expect(v2.containsKey('meal_images'), isFalse);
      expect(v2['schema_version'], equals(2));

      final v3Empty = BackupNormalizer.decodeAndNormalize('{"meals": [], "meal_images": []}');
      expect(v3Empty.containsKey('meal_images'), isTrue);
      expect(v3Empty['schema_version'], equals(3));

      final v3Es = BackupNormalizer.decodeAndNormalize(json.encode({
        'imagenes_comidas': [
          {
            'id': '  ',
            'id_comida': 'm1',
            'ruta': '/img/top.jpg',
            'orden': '2',
            'angulo': 'top',
          }
        ],
      }));
      expect(v3Es['schema_version'], equals(3));
      final imgEs = (v3Es['meal_images'] as List).first as Map<String, dynamic>;
      expect(imgEs['id'], isNull);
      expect(imgEs['meal_id'], equals('m1'));
      expect(imgEs['image_path'], equals('/img/top.jpg'));
      expect(imgEs['sort_order'], equals(2));
      expect(imgEs['angle_label'], equals('top'));

      final v3Camel = BackupNormalizer.decodeAndNormalize(json.encode({
        'mealImages': [
          {'id': 'img-c', 'mealId': 'm2', 'imagePath': '/img/side.jpg', 'sortOrder': 1, 'angleLabel': 'side'}
        ],
      }));
      final imgCamel = (v3Camel['meal_images'] as List).first as Map<String, dynamic>;
      expect(imgCamel['id'], equals('img-c'));
      expect(imgCamel['meal_id'], equals('m2'));
      expect(imgCamel['image_path'], equals('/img/side.jpg'));
      expect(imgCamel['sort_order'], equals(1));
      expect(imgCamel['angle_label'], equals('side'));
    });

    test('normaliza fasting_logs, calibrated_dishware y meal_templates en español e inglés', () {
      final payload = BackupNormalizer.decodeAndNormalize(json.encode({
        'ayuno': [
          {
            'id': 'f1',
            'inicio': '2026-10-01T20:00:00.000',
            'horas_objetivo': 18,
            'fin': '',
            'activo': 'true',
            'notas': 'Ayuno 18/6',
          }
        ],
        'vajilla': [
          {
            'id': 'd1',
            'nombre': 'Bowl cerámico',
            'diametro_cm': 20.5,
            'profundidad_cm': 6.0,
            'forma': 'bowl',
            'por_defecto': true,
          }
        ],
        'plantillas': [
          {
            'id': 't1',
            'nombre': 'Desayuno Proteico',
            'tipo_comida': 'Desayuno',
            'calorias': 520,
            'proteinas': 38,
            'carbos': 45,
            'grasa': 18,
            'items_json': '',
            'ingredientes': [
              {'name': 'Huevo', 'estimated_grams': 100, 'calories': 155, 'protein': 13, 'carbs': 1, 'fat': 11}
            ],
          }
        ],
      }));

      final fast = (payload['fasting_logs'] as List).first as Map<String, dynamic>;
      expect(fast['is_active'], equals(1));
      expect(fast['end_time'], isNull);
      expect(fast['target_hours'], equals(18));
      expect(fast['notes'], equals('Ayuno 18/6'));

      final dish = (payload['calibrated_dishware'] as List).first as Map<String, dynamic>;
      expect(dish['name'], equals('Bowl cerámico'));
      expect(dish['diameter_cm'], equals(20.5));
      expect(dish['depth_cm'], equals(6.0));
      expect(dish['shape'], equals('bowl'));
      expect(dish['is_default'], equals(1));

      final tpl = (payload['meal_templates'] as List).first as Map<String, dynamic>;
      expect(tpl['name'], equals('Desayuno Proteico'));
      expect(tpl['meal_type'], equals('Desayuno'));
      expect(tpl['protein'], equals(38));
      expect(tpl['items_json'], isA<String>());
      final items = json.decode(tpl['items_json'] as String) as List;
      expect(items, hasLength(1));
      expect((items.first as Map)['name'], equals('Huevo'));
    });

    test('no filtra alias camelCase/legacy que sobreescriban campos canónicos en los modelos', () {
      final normalized = BackupNormalizer.decodeAndNormalize(json.encode({
        'meal_images': [
          {'id': '  ', 'mealId': 'm1', 'imagePath': '/a.jpg', 'sortOrder': '2', 'angleLabel': 'top'}
        ],
        'fasting_logs': [
          {'id': 'f-alias', 'start_time': '2026-12-01T20:00:00.000', 'endTime': '', 'is_active': 0, 'isActive': true}
        ],
        'calibrated_dishware': [
          {'id': 'd-alias', 'name': 'Plato', 'diameter_cm': 24, 'is_default': 0, 'isDefault': true}
        ],
        'meal_templates': [
          {
            'id': 't-alias',
            'name': 'Plantilla',
            'items': [],
            'items_json': '[{"name":"Avena","estimated_grams":50,"calories":190,"protein":7,"carbs":33,"fat":3}]',
          }
        ],
      }));

      final img = (normalized['meal_images'] as List).first as Map<String, dynamic>;
      expect(img.containsKey('mealId'), isFalse);
      expect(img.containsKey('imagePath'), isFalse);
      expect(img.containsKey('sortOrder'), isFalse);
      expect(img.containsKey('angleLabel'), isFalse);

      final fastMap = (normalized['fasting_logs'] as List).first as Map<String, dynamic>;
      expect(fastMap.containsKey('endTime'), isFalse);
      expect(fastMap.containsKey('isActive'), isFalse);
      final fast = FastingLog.fromMap(fastMap);
      expect(fast.endTime, isNull);
      expect(fast.isActive, isFalse);

      final dishMap = (normalized['calibrated_dishware'] as List).first as Map<String, dynamic>;
      expect(dishMap.containsKey('isDefault'), isFalse);
      expect(CalibratedDishware.fromMap(dishMap).isDefault, isFalse);

      final tplMap = (normalized['meal_templates'] as List).first as Map<String, dynamic>;
      expect(tplMap.containsKey('items'), isFalse);
      final tpl = MealTemplate.fromMap(tplMap);
      expect(tpl.items, hasLength(1));
      expect(tpl.items.first.name, equals('Avena'));
    });
  });
}
