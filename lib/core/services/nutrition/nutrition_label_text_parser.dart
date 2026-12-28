import 'package:flutter/foundation.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/services/atwater_validator.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

/// Structured outcome from local regex parsing of OCR nutrition-label text.
@immutable
class NutritionLabelParseResult {
  final PantryItem? item;
  final bool hasCoreMacros;
  final bool atwaterPassed;
  final String rawText;
  final List<String> missingFields;

  const NutritionLabelParseResult({
    required this.item,
    required this.hasCoreMacros,
    required this.atwaterPassed,
    required this.rawText,
    this.missingFields = const [],
  });

  /// True only when all core macros were extracted and pass Atwater 4-4-9 sanity.
  bool get isConfident => item != null && hasCoreMacros && atwaterPassed;
}

/// Pure-Dart ES/EN Nutrition Facts OCR parser backed by [AtwaterValidator].
class NutritionLabelTextParser {
  NutritionLabelTextParser._();

  static final RegExp _servingRe = RegExp(
    r'(?:tama[ñn]o\s+de\s+(?:la\s+)?porci[oó]n|porci[oó]n|serving\s+size)\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*(g|gr|gramos|grams|ml|oz)\b',
    caseSensitive: false,
  );
  static final RegExp _caloriesRe = RegExp(
    r'(?:calor[ií]as|calories|valor\s+energ[eé]tico|energ[ií]a|energy)\s*[:\-]?\s*(\d+(?:[.,]\d+)?)(?![\d.,]|\s*kj\b)\s*(?:kcal|cal)?',
    caseSensitive: false,
  );
  static final RegExp _caloriesUnitFallbackRe = RegExp(
    r'\b(\d+(?:[.,]\d+)?)\s*kcal\b',
    caseSensitive: false,
  );
  static final RegExp _proteinRe = RegExp(
    r'(?:prote[ií]nas?|protein)\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*g?\b',
    caseSensitive: false,
  );
  static final RegExp _carbsRe = RegExp(
    r'(?:carbohidratos(?:\s+total(?:es)?)?|hidratos\s+de\s+carbono|total\s+carb(?:ohydrate)?s?|carbs?)\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*g?\b',
    caseSensitive: false,
  );
  static final RegExp _fatRe = RegExp(
    r'(?:grasas?(?:\s+total(?:es)?)?|total\s+fat|l[ií]pidos)(?!\s*(?:saturad|trans|mono|poli))\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*g?\b',
    caseSensitive: false,
  );
  static final RegExp _fiberRe = RegExp(
    r'(?:fibra(?:\s+(?:dietaria|diet[eé]tica|alimentaria))?|dietary\s+fib(?:er|re)|fib(?:er|re))\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*g?\b',
    caseSensitive: false,
  );
  static final RegExp _sugarRe = RegExp(
    r'(?:az[uú]cares(?:\s+total(?:es)?)?|total\s+sugars?|sugars?)\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*g?\b',
    caseSensitive: false,
  );
  static final RegExp _sodiumRe = RegExp(
    r'(?:sodio|sodium)\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*(mg|g)?\b',
    caseSensitive: false,
  );
  static final RegExp _headerNoiseRe = RegExp(
    r'^(?:informaci[oó]n\s+nutricional|datos\s+nutricionales|nutrition\s+facts|amount\s+per\s+serving|por\s+porci[oó]n|%?\s*(?:valor\s+diario|daily\s+value)|ingredientes|ingredients)$',
    caseSensitive: false,
  );

  static NutritionLabelParseResult parse(
    String rawText, {
    String? brandHint,
    String? fallbackName,
  }) {
    final cleanText = rawText.trim();
    if (cleanText.isEmpty) {
      return NutritionLabelParseResult(
        item: null,
        hasCoreMacros: false,
        atwaterPassed: false,
        rawText: rawText,
        missingFields: const ['calories', 'protein', 'carbs', 'fat'],
      );
    }

    final normalized = cleanText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList(growable: false);

    final calories = _extractNumber(lines, _caloriesRe) ??
        _extractNumber(lines, _caloriesUnitFallbackRe);
    final protein = _extractNumber(lines, _proteinRe);
    final carbs = _extractNumber(lines, _carbsRe);
    final fat = _extractNumber(lines, _fatRe);
    final fiber = _extractNumber(lines, _fiberRe) ?? 0.0;
    final sugar = _extractNumber(lines, _sugarRe) ?? 0.0;
    final sodium = _extractSodiumMg(lines) ?? 0.0;
    final serving = _extractServing(lines);

    final missing = <String>[
      if (calories == null) 'calories',
      if (protein == null) 'protein',
      if (carbs == null) 'carbs',
      if (fat == null) 'fat',
    ];
    if (calories == null || protein == null || carbs == null || fat == null) {
      return NutritionLabelParseResult(
        item: null,
        hasCoreMacros: false,
        atwaterPassed: false,
        rawText: cleanText,
        missingFields: missing,
      );
    }

    final productName = _inferProductName(lines, brandHint: brandHint, fallback: fallbackName);
    final hasEnergy = calories > 0 || (protein + carbs + fat) > 0;
    final check = AtwaterValidator.validateItem(
      FoodItem(
        name: productName,
        estimatedGrams: serving.size,
        calories: calories,
        protein: protein,
        carbs: carbs,
        fat: fat,
      ),
    );
    final atwaterPassed = hasEnergy && !check.isFlagged;

    final item = PantryItem(
      name: productName,
      brand: brandHint?.trim().isNotEmpty == true ? brandHint!.trim() : null,
      category: 'Despensa',
      calories: calories,
      protein: protein,
      carbs: carbs,
      fat: fat,
      servingSize: serving.size,
      servingUnit: serving.unit,
      fiber: fiber,
      sodium: sodium,
      sugar: sugar,
      isVerifiedByUser: false,
    );

    return NutritionLabelParseResult(
      item: item,
      hasCoreMacros: true,
      atwaterPassed: atwaterPassed,
      rawText: cleanText,
      missingFields: const [],
    );
  }

  static double? _parseDecimal(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final value = double.tryParse(raw.replaceAll(',', '.'));
    if (value == null || !value.isFinite || value < 0) return null;
    return value;
  }

  static double? _extractNumber(List<String> lines, RegExp pattern) {
    for (final line in lines) {
      final match = pattern.firstMatch(line);
      if (match != null) {
        final value = _parseDecimal(match.group(1));
        if (value != null) return value;
      }
    }
    return null;
  }

  static double? _extractSodiumMg(List<String> lines) {
    for (final line in lines) {
      final match = _sodiumRe.firstMatch(line);
      if (match != null) {
        final value = _parseDecimal(match.group(1));
        if (value == null) continue;
        final unit = match.group(2)?.toLowerCase();
        return unit == 'g' ? value * 1000.0 : value;
      }
    }
    return null;
  }

  static ({double size, String unit}) _extractServing(List<String> lines) {
    for (final line in lines) {
      final match = _servingRe.firstMatch(line);
      if (match != null) {
        final value = _parseDecimal(match.group(1));
        if (value != null && value > 0) {
          final rawUnit = (match.group(2) ?? 'g').toLowerCase();
          final unit = switch (rawUnit) {
            'gr' || 'gramos' || 'grams' => 'g',
            _ => rawUnit,
          };
          return (size: value, unit: unit);
        }
      }
    }
    return (size: 100.0, unit: 'g');
  }

  static String _inferProductName(
    List<String> lines, {
    String? brandHint,
    String? fallback,
  }) {
    for (final line in lines.take(4)) {
      if (line.length < 3 || line.length > 60) continue;
      if (_headerNoiseRe.hasMatch(line)) continue;
      if (_caloriesRe.hasMatch(line) ||
          _proteinRe.hasMatch(line) ||
          _carbsRe.hasMatch(line) ||
          _fatRe.hasMatch(line) ||
          _servingRe.hasMatch(line)) {
        continue;
      }
      if (RegExp(r'^[0-9.,\s%]+$').hasMatch(line)) continue;
      return line;
    }
    if (brandHint != null && brandHint.trim().isNotEmpty) return brandHint.trim();
    if (fallback != null && fallback.trim().isNotEmpty) return fallback.trim();
    return 'Producto escaneado';
  }
}
