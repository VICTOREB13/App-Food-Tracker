import 'dart:convert';
import 'dart:isolate';
import 'backup_correction_memory_helper.dart';

/// Adaptive normalizer supporting v1, v2, v3, and v4 backups with translation of
/// Spanish keys, raw array wrapping, resilient truncated JSON repair, and isolate execution.
class BackupNormalizer {
  /// Decodes and normalizes a backup JSON string into a standardized Map.
  /// Callable directly or via [Isolate.run].
  static Map<String, dynamic> decodeAndNormalize(String jsonString) {
    dynamic decoded;
    try {
      decoded = json.decode(jsonString);
    } on FormatException catch (originalException) {
      try {
        decoded = json.decode(tryRepairTruncatedJson(jsonString));
      } catch (_) {
        throw originalException;
      }
    }

    if (decoded is List) {
      for (final element in decoded) {
        if (element is! Map) {
          throw const FormatException('El archivo de respaldo no tiene el formato JSON esperado.');
        }
      }
      return {
        'schema_version': 1,
        'export_date': DateTime.now().toIso8601String(),
        'meals': decoded.map((e) => _normalizeMealItem(Map<String, dynamic>.from(e as Map))).toList(),
        'pantry_items': <Map<String, dynamic>>[],
        'weight_logs': <Map<String, dynamic>>[],
        'user_profile': null,
      };
    }
    if (decoded is! Map) {
      throw const FormatException('El archivo de respaldo no tiene el formato JSON esperado.');
    }

    final rawMap = Map<String, dynamic>.from(decoded);
    final rawMeals = rawMap['meals'] ?? rawMap['comidas'] ?? rawMap['registros'] ?? rawMap['items'];
    final rawMealImages = rawMap['meal_images'] ?? rawMap['imagenes_comidas'] ?? rawMap['mealImages'];
    final rawPantry = rawMap['pantry_items'] ?? rawMap['despensa'] ?? rawMap['pantry'] ?? rawMap['articulos_despensa'];
    final rawWeights = rawMap['weight_logs'] ?? rawMap['pesos'] ?? rawMap['registros_peso'] ?? rawMap['historial_peso'];
    final rawProfile = rawMap['user_profile'] ?? rawMap['perfil'] ?? rawMap['perfil_usuario'] ?? rawMap['profile'];
    final rawTemplates = rawMap['meal_templates'] ?? rawMap['plantillas'] ?? rawMap['plantillas_comida'] ?? rawMap['mealTemplates'];
    final rawFasting = rawMap['fasting_logs'] ?? rawMap['ayuno'] ?? rawMap['registros_ayuno'] ?? rawMap['fastingLogs'];
    final rawDishware = rawMap['calibrated_dishware'] ?? rawMap['vajilla'] ?? rawMap['platos'] ?? rawMap['calibratedDishware'];
    final rawCorrectionMemory = rawMap['food_correction_memory'];
    final hasV3Images = rawMealImages is List;
    final hasV4CorrectionMemory = rawCorrectionMemory is List;

    final normalized = <String, dynamic>{
      'app': rawMap['app'] ?? 'Victor Engineer Food Tracker',
      'version': rawMap['version'] ?? (hasV4CorrectionMemory ? '4.0.0' : (hasV3Images ? '3.0.0' : '2.0.0')),
      'schema_version': rawMap['schema_version'] ?? (hasV4CorrectionMemory ? 4 : (hasV3Images ? 3 : 2)),
      'export_date': rawMap['export_date'] ?? DateTime.now().toIso8601String(),
      'meals': _mapList(rawMeals, _normalizeMealItem),
      'pantry_items': _mapList(rawPantry, _normalizePantryItem),
      'weight_logs': _mapList(rawWeights, _normalizeWeightLog),
      'user_profile': rawProfile is Map ? _normalizeUserProfile(Map<String, dynamic>.from(rawProfile)) : null,
    };

    // Preserve presence vs omission of `meal_images` (v3) and `food_correction_memory` (v4).
    // Ephemeral caches (`ai_cache`, `barcode_cache`) are intentionally excluded by allowlist.
    if (hasV3Images) normalized['meal_images'] = _mapList(rawMealImages, _normalizeMealImage);
    if (rawTemplates is List) normalized['meal_templates'] = _mapList(rawTemplates, _normalizeMealTemplate);
    if (rawFasting is List) normalized['fasting_logs'] = _mapList(rawFasting, _normalizeFastingLog);
    if (rawDishware is List) normalized['calibrated_dishware'] = _mapList(rawDishware, _normalizeDishware);
    if (hasV4CorrectionMemory) {
      normalized['food_correction_memory'] = BackupCorrectionMemoryHelper.normalizeList(rawCorrectionMemory);
    }
    return normalized;
  }

  /// Convenience helper executing decode and normalization in background isolate.
  static Future<Map<String, dynamic>> decodeAndNormalizeAsync(String jsonString) =>
      Isolate.run(() => decodeAndNormalize(jsonString));

  /// Repairs truncated JSON by closing unterminated strings, stripping dangling tokens,
  /// and closing pending braces/brackets in LIFO order.
  static String tryRepairTruncatedJson(String jsonString) {
    var text = jsonString.trimRight();
    if (text.isEmpty) return text;

    bool inStr = false, isEsc = false;
    for (int i = 0; i < text.length; i++) {
      final c = text[i];
      if (inStr) {
        if (isEsc) { isEsc = false; } else if (c == r'\') { isEsc = true; } else if (c == '"') { inStr = false; }
      } else if (c == '"') { inStr = true; }
    }
    if (inStr) {
      if (isEsc) text = text.substring(0, text.length - 1);
      text = '$text"';
    }

    var changed = true;
    while (changed && text.isNotEmpty) {
      changed = false;
      text = text.trimRight();
      if (text.endsWith('.') || text.endsWith(',') || text.endsWith(':')) {
        text = text.substring(0, text.length - 1).trimRight();
        changed = true;
        continue;
      }
      if (text.endsWith('"')) {
        final tail = _scanTail(text);
        if (tail != null && tail.inObject && tail.prevChar != ':') {
          text = text.substring(0, tail.startIndex).trimRight();
          if (text.endsWith(',')) text = text.substring(0, text.length - 1).trimRight();
          changed = true;
        }
      }
    }

    final stack = <String>[];
    inStr = false;
    isEsc = false;
    for (int i = 0; i < text.length; i++) {
      final c = text[i];
      if (inStr) {
        if (isEsc) { isEsc = false; } else if (c == r'\') { isEsc = true; } else if (c == '"') { inStr = false; }
      } else if (c == '"') { inStr = true; }
      else if (c == '{' || c == '[') { stack.add(c); }
      else if ((c == '}' && stack.isNotEmpty && stack.last == '{') ||
          (c == ']' && stack.isNotEmpty && stack.last == '[')) { stack.removeLast(); }
    }

    final buffer = StringBuffer(text);
    for (int i = stack.length - 1; i >= 0; i--) {
      buffer.write(stack[i] == '{' ? '}' : ']');
    }
    return buffer.toString();
  }

  /// Scans trailing structure to inspect if the last token is an unvalued key.
  static ({String? prevChar, bool inObject, int startIndex})? _scanTail(String s) {
    int lastStart = -1, lastEnd = -1;
    String? prevChar, runningPrev;
    final stack = <String>[];
    bool inStr = false, isEsc = false;

    for (int i = 0; i < s.length; i++) {
      final c = s[i];
      if (inStr) {
        if (isEsc) { isEsc = false; }
        else if (c == r'\') { isEsc = true; }
        else if (c == '"') { inStr = false; lastEnd = i; }
      } else {
        if (c == '"') { inStr = true; lastStart = i; prevChar = runningPrev; }
        else if (c == '{' || c == '[') { stack.add(c); }
        else if ((c == '}' && stack.isNotEmpty && stack.last == '{') ||
            (c == ']' && stack.isNotEmpty && stack.last == '[')) { stack.removeLast(); }
        if (c != ' ' && c != '\t' && c != '\n' && c != '\r') runningPrev = c;
      }
    }
    if (lastStart == -1 || lastEnd != s.length - 1) return null;
    return (prevChar: prevChar, inObject: stack.isNotEmpty && stack.last == '{', startIndex: lastStart);
  }

  static List<Map<String, dynamic>> _mapList(
    dynamic raw,
    Map<String, dynamic> Function(Map<String, dynamic>) fn,
  ) =>
      raw is List
          ? raw.whereType<Map>().map((m) => fn(Map<String, dynamic>.from(m))).toList()
          : <Map<String, dynamic>>[];

  static String? _optStr(dynamic v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }

  static int _toInt(dynamic v) => v is num ? v.toInt() : (int.tryParse(v?.toString().trim() ?? '') ?? 0);

  static int _toBoolInt(dynamic v) {
    if (v == true || v == 1) return 1;
    final s = v?.toString().trim().toLowerCase();
    return (s == '1' || s == 'true') ? 1 : 0;
  }

  static Map<String, dynamic> _normalizeMealItem(Map<String, dynamic> i) => {
    ...i,
    'name': i['name'] ?? i['nombre'] ?? i['alimento'] ?? 'Comida',
    'meal_type': i['meal_type'] ?? i['tipo'] ?? i['tipo_comida'] ?? 'Almuerzo',
    'date': i['date'] ?? i['fecha'] ?? DateTime.now().toIso8601String(),
    'calories': i['calories'] ?? i['calorias'] ?? 0.0,
    'protein': i['protein'] ?? i['proteina'] ?? i['proteinas'] ?? 0.0,
    'carbs': i['carbs'] ?? i['carbohidratos'] ?? i['carbos'] ?? 0.0,
    'fat': i['fat'] ?? i['grasas'] ?? i['grasa'] ?? 0.0,
    'fiber': i['fiber'] ?? i['fibra'] ?? 0.0, 'sodium': i['sodium'] ?? i['sodio'] ?? 0.0,
    'sugar': i['sugar'] ?? i['azucar'] ?? 0.0, 'notes': i['notes'] ?? i['notas'],
    'image_path': i['image_path'] ?? i['imagen'] ?? i['foto'],
    'ai_breakdown_json': i['ai_breakdown_json'] ?? i['desglose_ia'],
  };

  static Map<String, dynamic> _normalizeMealImage(Map<String, dynamic> i) => {
    'id': _optStr(i['id']),
    'meal_id': (i['meal_id'] ?? i['mealId'] ?? i['id_comida'] ?? '').toString().trim(),
    'image_path': (i['image_path'] ?? i['imagePath'] ?? i['imagen'] ?? i['ruta'] ?? '').toString().trim(),
    'sort_order': _toInt(i['sort_order'] ?? i['sortOrder'] ?? i['orden']),
    'angle_label': _optStr(i['angle_label'] ?? i['angleLabel'] ?? i['angulo']),
    'created_at': _optStr(i['created_at'] ?? i['createdAt'] ?? i['fecha_creacion']) ?? DateTime.now().toIso8601String(),
  };

  static Map<String, dynamic> _normalizePantryItem(Map<String, dynamic> i) => {
    ...i,
    'name': i['name'] ?? i['nombre'] ?? 'Alimento',
    'brand': i['brand'] ?? i['marca'], 'category': i['category'] ?? i['categoria'],
    'calories': i['calories'] ?? i['calorias'] ?? 0.0,
    'protein': i['protein'] ?? i['proteina'] ?? i['proteinas'] ?? 0.0,
    'carbs': i['carbs'] ?? i['carbohidratos'] ?? i['carbos'] ?? 0.0,
    'fat': i['fat'] ?? i['grasas'] ?? i['grasa'] ?? 0.0,
    'serving_size': i['serving_size'] ?? i['porcion'] ?? i['porcion_referencia'] ?? 100.0,
    'serving_unit': i['serving_unit'] ?? i['unidad'] ?? i['unidad_porcion'] ?? 'g',
    'package_weight': i['package_weight'] ?? i['peso_neto'] ?? i['peso_paquete'],
    'fiber': i['fiber'] ?? i['fibra'] ?? 0.0, 'sodium': i['sodium'] ?? i['sodio'] ?? 0.0,
    'sugar': i['sugar'] ?? i['azucar'] ?? 0.0, 'barcode': i['barcode'] ?? i['codigo_barras'],
    'is_favorite': i['is_favorite'] ?? i['favorito'] ?? i['es_favorito'] ?? 0,
  };

  static Map<String, dynamic> _normalizeWeightLog(Map<String, dynamic> i) => {
    ...i,
    'date': i['date'] ?? i['fecha'] ?? DateTime.now().toIso8601String(),
    'weight': i['weight'] ?? i['peso'] ?? 0.0, 'notes': i['notes'] ?? i['notas'],
  };

  static Map<String, dynamic> _normalizeUserProfile(Map<String, dynamic> p) => {
    ...p,
    'name': p['name'] ?? p['nombre'], 'age': p['age'] ?? p['edad'] ?? 25,
    'gender': p['gender'] ?? p['genero'] ?? 'male',
    'height': p['height'] ?? p['altura'] ?? p['altura_cm'] ?? 170.0,
    'weight': p['weight'] ?? p['peso'] ?? p['peso_kg'] ?? 70.0,
    'activity_level': p['activity_level'] ?? p['nivel_actividad'] ?? 'sedentary',
    'body_goal': p['body_goal'] ?? p['meta'] ?? p['objetivo'] ?? 'maintenance',
    'estimated_steps': p['estimated_steps'] ?? p['pasos_estimados'] ?? 8000,
    'bmr': p['bmr'] ?? p['tmb'] ?? 1600.0, 'tdee': p['tdee'] ?? 2200.0,
    'target_calories': p['target_calories'] ?? p['calorias_objetivo'] ?? 2000.0,
    'target_protein': p['target_protein'] ?? p['proteina_objetivo'] ?? p['target_protein_g'] ?? 140.0,
    'target_carbs': p['target_carbs'] ?? p['carbos_objetivo'] ?? p['target_carbs_g'] ?? 200.0,
    'target_fat': p['target_fat'] ?? p['grasa_objetivo'] ?? p['target_fat_g'] ?? 60.0,
    'master_prompt': p['master_prompt'],
    'updated_at': p['updated_at'] ?? p['fecha_actualizacion'] ?? DateTime.now().toIso8601String(),
  };

  static Map<String, dynamic> _normalizeFastingLog(Map<String, dynamic> i) => {
    'id': _optStr(i['id']),
    'start_time': _optStr(i['start_time'] ?? i['startTime'] ?? i['inicio']) ?? DateTime.now().toIso8601String(),
    'target_hours': i['target_hours'] ?? i['targetHours'] ?? i['horas_objetivo'] ?? 16.0,
    'end_time': _optStr(i['end_time'] ?? i['endTime'] ?? i['fin']),
    'is_active': _toBoolInt(i['is_active'] ?? i['isActive'] ?? i['activo']),
    'notes': i['notes'] ?? i['notas'],
  };

  static Map<String, dynamic> _normalizeDishware(Map<String, dynamic> i) => {
    'id': _optStr(i['id']),
    'name': i['name'] ?? i['nombre'] ?? 'Plato calibrado',
    'diameter_cm': i['diameter_cm'] ?? i['diameterCm'] ?? i['diametro_cm'] ?? i['diametro'] ?? 24.0,
    'depth_cm': i['depth_cm'] ?? i['depthCm'] ?? i['profundidad_cm'] ?? i['profundidad'] ?? 0.0,
    'shape': i['shape'] ?? i['forma'] ?? 'circle',
    'is_default': _toBoolInt(i['is_default'] ?? i['isDefault'] ?? i['por_defecto']),
    'created_at': _optStr(i['created_at'] ?? i['createdAt'] ?? i['fecha_creacion']) ?? DateTime.now().toIso8601String(),
  };

  static Map<String, dynamic> _normalizeMealTemplate(Map<String, dynamic> i) {
    final rawJson = i['items_json'] ?? i['itemsJson'];
    final rawItems = i['items'] ?? i['ingredientes'];
    final itemsJson = (rawJson is String && rawJson.trim().isNotEmpty)
        ? rawJson
        : (rawJson is List ? json.encode(rawJson) : (rawItems is List ? json.encode(rawItems) : '[]'));
    return {
      'id': _optStr(i['id']),
      'name': i['name'] ?? i['nombre'] ?? 'Plantilla de comida',
      'meal_type': i['meal_type'] ?? i['mealType'] ?? i['tipo'] ?? i['tipo_comida'] ?? 'Almuerzo',
      'calories': i['calories'] ?? i['calorias'] ?? 0.0,
      'protein': i['protein'] ?? i['proteina'] ?? i['proteinas'] ?? 0.0,
      'carbs': i['carbs'] ?? i['carbohidratos'] ?? i['carbos'] ?? 0.0,
      'fat': i['fat'] ?? i['grasas'] ?? i['grasa'] ?? 0.0,
      'fiber': i['fiber'] ?? i['fibra'] ?? 0.0, 'sodium': i['sodium'] ?? i['sodio'] ?? 0.0,
      'sugar': i['sugar'] ?? i['azucar'] ?? 0.0, 'items_json': itemsJson,
      'created_at': _optStr(i['created_at'] ?? i['createdAt'] ?? i['fecha_creacion']) ?? DateTime.now().toIso8601String(),
    };
  }
}
