import 'dart:convert';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:food_tracker/core/models/model_sanitizer.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';

/// Parsed AI telemetry and Decision Gate metadata stored inside `aiBreakdownJson`.
class MealTelemetryData {
  final int? confidencePercentage;
  final int? calorieErrorMargin;
  final bool isPartial;
  final String? modelUsed;
  final bool isFallback;
  final String? fallbackReason;
  final String? thinkingLevel;
  final String? reasoning;
  final bool decisionGateFailOpen;
  final String? decisionGateReason;

  const MealTelemetryData({
    this.confidencePercentage,
    this.calorieErrorMargin,
    this.isPartial = false,
    this.modelUsed,
    this.isFallback = false,
    this.fallbackReason,
    this.thinkingLevel,
    this.reasoning,
    this.decisionGateFailOpen = false,
    this.decisionGateReason,
  });
}

/// Shared codec for decoding, normalizing, and encoding `Meal.aiBreakdownJson`.
class MealBreakdownCodec {
  MealBreakdownCodec._();

  @visibleForTesting
  static int debugTelemetryParseCount = 0;

  @visibleForTesting
  static int debugItemsParseCount = 0;

  static const List<String> confidenceKeys = ['porcentaje_certeza', 'confidence_percentage', 'certeza'];
  static const List<String> marginKeys = ['margen_error_kcal', 'calorie_error_margin', 'margen_error'];

  /// Strips optional markdown fences and extracts the outermost JSON object or array.
  static String cleanJson(String raw) {
    final cleaned = raw.trim();
    final fenceMatch = RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```').firstMatch(cleaned);
    if (fenceMatch != null) return fenceMatch.group(1)!.trim();
    final firstBrace = cleaned.indexOf('{');
    final lastBrace = cleaned.lastIndexOf('}');
    final firstBracket = cleaned.indexOf('[');
    final lastBracket = cleaned.lastIndexOf(']');
    if (firstBrace != -1 && lastBrace > firstBrace && (firstBracket == -1 || firstBrace < firstBracket)) {
      return cleaned.substring(firstBrace, lastBrace + 1).trim();
    } else if (firstBracket != -1 && lastBracket > firstBracket) {
      return cleaned.substring(firstBracket, lastBracket + 1).trim();
    }
    return cleaned;
  }

  /// Decodes a JSON object from [raw], returning `null` if invalid or not a map.
  static Map<String, dynamic>? decodeMap(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = json.decode(cleanJson(raw));
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String? nonEmpty(Object? value) {
    final text = value?.toString().trim();
    return (text != null && text.isNotEmpty) ? text : null;
  }

  static int? parseMetricFromMap(Map<String, dynamic>? map, List<String> keys) {
    if (map == null) return null;
    for (final k in keys) {
      final val = map[k];
      if (val is num) return val.toInt();
      if (val is String) {
        final n = num.tryParse(val.replaceAll(RegExp(r'[^0-9.-]'), ''));
        if (n != null) return n.round();
      }
    }
    return null;
  }

  static int? parseMetric(String? raw, List<String> keys) =>
      parseMetricFromMap(decodeMap(raw), keys);

  /// Parses model, reasoning (`razonamiento_volumetrico` / `reasoning`), and Decision Gate metadata,
  /// inspecting nested `rawJson` when top-level keys are absent.
  static MealTelemetryData parseTelemetry(String? raw) {
    assert(() {
      debugTelemetryParseCount++;
      return true;
    }());
    final decoded = decodeMap(raw);
    if (decoded == null) return const MealTelemetryData();

    var reasoning = nonEmpty(decoded['razonamiento_volumetrico'] ?? decoded['reasoning']);
    var fallbackReason = nonEmpty(decoded['fallback_reason'] ?? decoded['fallbackReason']);
    var gateFailOpen = decoded['decision_gate_fail_open'] == true || decoded['decisionGateFailOpen'] == true;
    var gateReason = nonEmpty(decoded['decision_gate_reason'] ?? decoded['decisionGateReason']);

    final nestedRaw = decoded['rawJson'];
    if (nestedRaw != null &&
        (reasoning == null || fallbackReason == null || !gateFailOpen || gateReason == null)) {
      final nested = nestedRaw is Map<String, dynamic> ? nestedRaw : decodeMap(nestedRaw.toString());
      if (nested != null) {
        reasoning ??= nonEmpty(nested['razonamiento_volumetrico'] ?? nested['reasoning']);
        fallbackReason ??= nonEmpty(nested['fallback_reason'] ?? nested['fallbackReason']);
        if (!gateFailOpen) {
          gateFailOpen = nested['decision_gate_fail_open'] == true || nested['decisionGateFailOpen'] == true;
        }
        gateReason ??= nonEmpty(nested['decision_gate_reason'] ?? nested['decisionGateReason']);
      }
    }

    return MealTelemetryData(
      confidencePercentage: parseMetricFromMap(decoded, confidenceKeys),
      calorieErrorMargin: parseMetricFromMap(decoded, marginKeys),
      isPartial: decoded['is_partial'] == true || decoded['isPartial'] == true,
      modelUsed: nonEmpty(decoded['model_used'] ?? decoded['modelUsed']),
      isFallback: decoded['is_fallback'] == true || decoded['isFallback'] == true,
      fallbackReason: fallbackReason,
      thinkingLevel: nonEmpty(decoded['thinking_level'] ?? decoded['thinkingLevel']),
      reasoning: reasoning,
      decisionGateFailOpen: gateFailOpen,
      decisionGateReason: gateReason,
    );
  }

  /// Resolves the canonical `aiBreakdownJson` payload for [Meal] construction.
  static String? resolveBreakdownJson({
    String? rawJson,
    List<FoodItem>? items,
    required String name,
    num? calories,
    num? protein,
    num? carbs,
    num? fat,
    num? fiber,
    num? sodium,
    num? sugar,
  }) {
    if (items == null || items.isEmpty) return rawJson;
    return encodeBreakdown(
      name: name,
      items: items,
      calories: ModelSanitizer.clampDouble(calories),
      protein: ModelSanitizer.clampDouble(protein),
      carbs: ModelSanitizer.clampDouble(carbs),
      fat: ModelSanitizer.clampDouble(fat),
      fiber: ModelSanitizer.clampDouble(fiber),
      sodium: ModelSanitizer.clampDouble(sodium, max: 50000.0),
      sugar: ModelSanitizer.clampDouble(sugar),
      sourceJson: rawJson,
      clampMetrics: true,
    );
  }

  /// Encodes meal totals, items, and preserved telemetry metadata into JSON.
  static String encodeBreakdown({
    required String name,
    required List<FoodItem> items,
    required double calories,
    required double protein,
    required double carbs,
    required double fat,
    required double fiber,
    required double sodium,
    required double sugar,
    String? sourceJson,
    bool clampMetrics = false,
  }) {
    final t = parseTelemetry(sourceJson);
    final conf = clampMetrics && t.confidencePercentage != null
        ? t.confidencePercentage!.clamp(0, 100)
        : t.confidencePercentage;
    final margin = clampMetrics && t.calorieErrorMargin != null
        ? t.calorieErrorMargin!.clamp(0, 2000)
        : t.calorieErrorMargin;

    return json.encode({
      'plato': name,
      'items': items.map((e) => e.toJson()).toList(),
      'totales': {
        'calorias': calories,
        'proteina_g': protein,
        'carbohidratos_g': carbs,
        'grasas_g': fat,
        'fibra_g': fiber,
        'sodio_mg': sodium,
        'azucar_g': sugar,
      },
      if (conf != null) 'porcentaje_certeza': conf,
      if (margin != null) 'margen_error_kcal': margin,
      if (t.isPartial) 'is_partial': true,
      if (t.modelUsed != null) 'model_used': t.modelUsed,
      if (t.isFallback) 'is_fallback': true,
      if (t.fallbackReason != null) 'fallback_reason': t.fallbackReason,
      if (t.thinkingLevel != null) 'thinking_level': t.thinkingLevel,
      if (t.reasoning != null) 'razonamiento_volumetrico': t.reasoning,
      if (t.decisionGateFailOpen) 'decision_gate_fail_open': true,
      if (t.decisionGateReason != null) 'decision_gate_reason': t.decisionGateReason,
    });
  }

  /// Parses structured `FoodItem` entries from raw JSON arrays, maps, or comma-separated strings.
  static List<FoodItem> parseItems(String? raw) {
    assert(() {
      debugItemsParseCount++;
      return true;
    }());
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = json.decode(cleanJson(raw));
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().map((e) => FoodItem.fromJson(e)).toList();
      } else if (decoded is Map<String, dynamic>) {
        final dynamic itemsList = decoded['items'] ?? decoded['ingredientes'] ?? decoded['alimentos'] ??
            decoded['ingredients'] ?? decoded['componentes'] ?? decoded['desglose'] ??
            decoded['food_items'] ?? decoded['foods'];
        if (itemsList is List) {
          return [
            for (final entry in itemsList)
              if (entry is Map<String, dynamic>)
                FoodItem.fromJson(entry)
              else if (entry is String && entry.trim().isNotEmpty)
                FoodItem(name: entry.trim(), estimatedGrams: 100, calories: 0, protein: 0, carbs: 0, fat: 0),
          ];
        } else if (itemsList is Map<String, dynamic>) {
          return [
            for (final entry in itemsList.entries)
              if (entry.value is Map<String, dynamic>)
                FoodItem.fromJson({
                  if (!(entry.value as Map<String, dynamic>).containsKey('alimento') &&
                      !(entry.value as Map<String, dynamic>).containsKey('nombre') &&
                      !(entry.value as Map<String, dynamic>).containsKey('name'))
                    'alimento': entry.key,
                  ...entry.value as Map<String, dynamic>,
                })
              else
                FoodItem(name: entry.key, estimatedGrams: 100, calories: 0, protein: 0, carbs: 0, fat: 0),
          ];
        } else if (itemsList is String && itemsList.trim().isNotEmpty) {
          return itemsList.split(RegExp(r'[,;\n]')).map((e) => e.trim()).where((e) => e.isNotEmpty)
              .map((name) => FoodItem(name: name, estimatedGrams: 100, calories: 0, protein: 0, carbs: 0, fat: 0))
              .toList();
        }
      }
    } catch (_) {}
    return const [];
  }
}
