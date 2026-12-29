import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/utils/text_normalizer.dart';
import 'package:food_tracker/core/domain/food_item.dart';
import 'package:food_tracker/core/domain/meal_decomposer.dart';
import 'package:food_tracker/core/domain/pantry_item.dart';

/// Quantity and normalized food phrase extracted from a spoken meal segment.
@immutable
class ParsedSpeechComponent {
  final String rawSegment;
  final String foodQuery;
  final double quantity;
  final String? unit;

  const ParsedSpeechComponent({
    required this.rawSegment,
    required this.foodQuery,
    required this.quantity,
    this.unit,
  });
}

/// Result of Stage-1 offline speech parsing against the user's pantry/catalog.
@immutable
class LocalSpeechParseResult {
  final String dishName;
  final List<FoodItem> items;
  final List<String> unmatchedComponents;
  final double totalCalories;
  final double totalProtein;
  final double totalCarbs;
  final double totalFat;
  final bool isConfident;

  const LocalSpeechParseResult({
    required this.dishName,
    required this.items,
    required this.unmatchedComponents,
    required this.totalCalories,
    required this.totalProtein,
    required this.totalCarbs,
    required this.totalFat,
    required this.isConfident,
  });
}

/// Pure-Dart Stage-1 voice meal parser using [MealDecomposer], ES/EN quantity
/// regexes, and pantry/catalog matching to log known meals with zero LLM tokens.
class LocalSpeechMealParser {
  LocalSpeechMealParser._();

  static const Map<String, double> _wordNumbers = {
    'un': 1, 'uno': 1, 'una': 1, 'dos': 2, 'tres': 3, 'cuatro': 4,
    'cinco': 5, 'seis': 6, 'siete': 7, 'ocho': 8, 'medio': 0.5, 'media': 0.5,
    'a': 1, 'an': 1, 'one': 1, 'two': 2, 'three': 3, 'four': 4,
    'five': 5, 'six': 6, 'half': 0.5,
  };

  static const Map<String, double> _unitGrams = {
    'g': 1, 'gr': 1, 'gramo': 1, 'gramos': 1, 'gram': 1, 'grams': 1,
    'kg': 1000, 'ml': 1, 'oz': 28.35,
    'taza': 200, 'tazas': 200, 'cup': 200, 'cups': 200,
    'cucharada': 15, 'cucharadas': 15, 'tbsp': 15,
    'cucharadita': 5, 'cucharaditas': 5, 'tsp': 5,
    'rebanada': 30, 'rebanadas': 30, 'slice': 30, 'slices': 30,
  };

  static final RegExp _leadingFillerRe = RegExp(
    r'^(?:hoy\s+)?(?:me\s+)?(?:com[ií]|cen[eé]|almorc[eé]|desayun[eé]|tom[eé]|i\s+ate|i\s+had|ate|had)\s+',
    caseSensitive: false,
  );
  static final RegExp _numericQtyRe = RegExp(
    r'^(\d+(?:[.,]\d+)?)\s*(kg|g|gr|gramos?|grams?|ml|oz|tazas?|cups?|cucharadas?|tbsp|cucharaditas?|tsp|rebanadas?|slices?|unidades?|unidad|piezas?|pieces?|porci[oó]n(?:es)?|servings?)?\s*(?:de\s+|del\s+|of\s+)?(.+)$',
    caseSensitive: false,
  );
  static final RegExp _wordQtyRe = RegExp(
    r'^(un|uno|una|dos|tres|cuatro|cinco|seis|siete|ocho|medio|media|one|two|three|four|five|six|half|an?)\s+(?:(kg|g|gr|gramos?|grams?|ml|oz|tazas?|cups?|cucharadas?|tbsp|cucharaditas?|tsp|rebanadas?|slices?|unidades?|unidad|piezas?|pieces?|porci[oó]n(?:es)?|servings?)\s+)?(?:de\s+|del\s+|of\s+)?(.+)$',
    caseSensitive: false,
  );
  static final RegExp _trailingMealContextRe = RegExp(
    r'\s+(?:para\s+(?:el\s+)?(?:desayuno|almuerzo|cena|merienda)|for\s+(?:breakfast|lunch|dinner|snack))$',
    caseSensitive: false,
  );

  /// Extracts normalized food query phrases per component for targeted FTS5 pantry lookups.
  static List<String> extractFoodQueries(String transcript) {
    final cleaned = transcript
        .trim()
        .replaceAllMapped(RegExp(r'(\d),(\d)'), (m) => '${m[1]}.${m[2]}')
        .replaceAll(_leadingFillerRe, '')
        .replaceAll(_trailingMealContextRe, '')
        .trim();
    if (cleaned.isEmpty) return const [];
    final segments = MealDecomposer.extractComponents(cleaned);
    final source = segments.isEmpty ? [cleaned] : segments;
    return source
        .map((s) => parseComponent(s).foodQuery.trim())
        .where((q) => q.isNotEmpty)
        .toSet()
        .toList(growable: false);
  }

  static LocalSpeechParseResult parse({
    required String transcript,
    required List<PantryItem> pantryItems,
  }) {
    final cleanedTranscript = transcript
        .trim()
        .replaceAllMapped(RegExp(r'(\d),(\d)'), (m) => '${m[1]}.${m[2]}')
        .replaceAll(_leadingFillerRe, '')
        .replaceAll(_trailingMealContextRe, '')
        .trim();

    if (cleanedTranscript.isEmpty) {
      return const LocalSpeechParseResult(
        dishName: '',
        items: [],
        unmatchedComponents: [],
        totalCalories: 0,
        totalProtein: 0,
        totalCarbs: 0,
        totalFat: 0,
        isConfident: false,
      );
    }

    final segments = MealDecomposer.extractComponents(cleanedTranscript);
    if (segments.isEmpty) {
      return LocalSpeechParseResult(
        dishName: cleanedTranscript,
        items: const [],
        unmatchedComponents: [cleanedTranscript],
        totalCalories: 0,
        totalProtein: 0,
        totalCarbs: 0,
        totalFat: 0,
        isConfident: false,
      );
    }

    final matchedItems = <FoodItem>[];
    final unmatched = <String>[];

    for (final segment in segments) {
      final parsed = parseComponent(segment);
      final match = _findBestPantryMatch(parsed.foodQuery, pantryItems);
      if (match == null) {
        unmatched.add(segment);
        continue;
      }
      final grams = _resolveGrams(parsed, match);
      matchedItems.add(
        match.toScaledFoodItem(
          gramsConsumed: grams,
          justification: 'Voz local: ${grams.toStringAsFixed(0)}g',
        ),
      );
    }

    final totalCal = matchedItems.fold(0.0, (sum, i) => sum + i.calories);
    final totalProt = matchedItems.fold(0.0, (sum, i) => sum + i.protein);
    final totalCarb = matchedItems.fold(0.0, (sum, i) => sum + i.carbs);
    final totalFat = matchedItems.fold(0.0, (sum, i) => sum + i.fat);
    final isConfident =
        matchedItems.isNotEmpty && unmatched.isEmpty && totalCal > 0;

    return LocalSpeechParseResult(
      dishName: matchedItems.length == 1
          ? matchedItems.first.name
          : matchedItems.map((e) => e.name).join(' + '),
      items: matchedItems,
      unmatchedComponents: unmatched,
      totalCalories: totalCal,
      totalProtein: totalProt,
      totalCarbs: totalCarb,
      totalFat: totalFat,
      isConfident: isConfident,
    );
  }

  static ParsedSpeechComponent parseComponent(String rawSegment) {
    final clean = rawSegment
        .trim()
        .replaceAll(_leadingFillerRe, '')
        .replaceAll(_trailingMealContextRe, '')
        .trim();

    final numMatch = _numericQtyRe.firstMatch(clean);
    if (numMatch != null) {
      final qty = double.tryParse((numMatch.group(1) ?? '1').replaceAll(',', '.')) ?? 1.0;
      final unit = numMatch.group(2)?.toLowerCase();
      final query = _cleanQuery(numMatch.group(3) ?? clean);
      return ParsedSpeechComponent(
        rawSegment: rawSegment,
        foodQuery: query,
        quantity: qty > 0 ? qty : 1.0,
        unit: unit,
      );
    }

    final wordMatch = _wordQtyRe.firstMatch(clean);
    if (wordMatch != null) {
      final word = (wordMatch.group(1) ?? '').toLowerCase();
      final qty = _wordNumbers[word] ?? 1.0;
      final unit = wordMatch.group(2)?.toLowerCase();
      final query = _cleanQuery(wordMatch.group(3) ?? clean);
      return ParsedSpeechComponent(
        rawSegment: rawSegment,
        foodQuery: query,
        quantity: qty,
        unit: unit,
      );
    }

    return ParsedSpeechComponent(
      rawSegment: rawSegment,
      foodQuery: _cleanQuery(clean),
      quantity: 1.0,
      unit: null,
    );
  }

  static String _cleanQuery(String raw) => raw
      .replaceAll(RegExp(r'^(?:de|del|el|la|los|las|of|the)\s+', caseSensitive: false), '')
      .trim();

  static double _resolveGrams(ParsedSpeechComponent parsed, PantryItem item) {
    final unit = parsed.unit;
    if (unit != null && _unitGrams.containsKey(unit)) {
      return (parsed.quantity * _unitGrams[unit]!).clamp(1.0, 5000.0);
    }
    final baseServing = item.servingSize > 0 ? item.servingSize : 100.0;
    return (parsed.quantity * baseServing).clamp(1.0, 5000.0);
  }

  static PantryItem? _findBestPantryMatch(
    String foodQuery,
    List<PantryItem> pantryItems,
  ) {
    final normalizedQuery = TextNormalizer.normalize(foodQuery);
    if (normalizedQuery.isEmpty || pantryItems.isEmpty) return null;
    final queryTokens = TextNormalizer.tokenize(normalizedQuery);

    PantryItem? bestItem;
    double bestScore = 0.0;

    for (final item in pantryItems) {
      final normName = TextNormalizer.normalize(item.name);
      final normBrand = TextNormalizer.normalize(item.brand);
      final keywords = (item.matchKeywords ?? '')
          .split(',')
          .map(TextNormalizer.normalize)
          .where((k) => k.isNotEmpty)
          .toList(growable: false);

      double score = 0.0;
      if (normName == normalizedQuery ||
          (normBrand.isNotEmpty && '$normName $normBrand' == normalizedQuery)) {
        score = 1.0;
      } else if (keywords.contains(normalizedQuery)) {
        score = 0.95;
      } else if (queryTokens.isNotEmpty) {
        final nameTokens = TextNormalizer.tokenize(normName);
        final keywordTokens = keywords.expand(TextNormalizer.tokenize).toSet();
        final allTokens = {...nameTokens, ...keywordTokens};
        final overlap = queryTokens.intersection(allTokens).length;
        if (overlap == queryTokens.length) {
          score = 0.85;
        } else if (overlap > 0 && nameTokens.isNotEmpty) {
          final ratio = overlap / queryTokens.length;
          if (ratio >= 0.75) {
            score = 0.75;
          }
        }
      }

      if (score > bestScore) {
        bestScore = score;
        bestItem = item;
      }
    }

    return bestScore >= 0.75 ? bestItem : null;
  }
}
