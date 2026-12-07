import 'package:flutter/foundation.dart';

/// Immutable result returned by the Decision Gate evaluation.
@immutable
class DecisionGateResult {
  final bool isFood;
  final String imageQuality;
  final String dishComplexity;
  final String mealCategory;
  final bool failOpen;
  final String? reason;

  const DecisionGateResult({
    required this.isFood,
    required this.imageQuality,
    required this.dishComplexity,
    required this.mealCategory,
    this.failOpen = false,
    this.reason,
  });

  /// Deterministic fail-open constructor on network timeout (>2500ms), error, or missing BYOK key.
  factory DecisionGateResult.failOpen({String? reason}) => DecisionGateResult(
        isFood: true,
        imageQuality: 'high',
        dishComplexity: 'medium',
        mealCategory: 'meal',
        failOpen: true,
        reason: reason,
      );

  factory DecisionGateResult.fromJson(Map<String, dynamic> json) {
    return DecisionGateResult(
      isFood: _parseBool(json['is_food'] ?? json['isFood'] ?? true),
      imageQuality: _parseString(json['image_quality'] ?? json['imageQuality'], 'high'),
      dishComplexity: _parseString(json['dish_complexity'] ?? json['dishComplexity'], 'medium'),
      mealCategory: _parseString(json['meal_category'] ?? json['mealCategory'], 'meal'),
      failOpen: false,
    );
  }

  /// Parses the official Gemini Decisions API (`POST /v1beta/decisions`) `answers` map.
  factory DecisionGateResult.fromDecisionsAnswers(Map<String, dynamic> answers) {
    final isFoodAns = answers['is_food'];
    bool isFood = true;
    if (isFoodAns is Map<String, dynamic>) {
      final noul = isFoodAns['noul'];
      final val = isFoodAns['value'];
      if (noul is num) {
        isFood = noul.toDouble() >= 0.5;
      } else if (val is num) {
        isFood = val.toDouble() >= 0.5;
      } else if (noul != null || val != null) {
        isFood = _parseBool(noul ?? val);
      }
    }

    return DecisionGateResult(
      isFood: isFood,
      imageQuality: _extractChoice(answers['image_quality'], 'high'),
      dishComplexity: _extractChoice(answers['dish_complexity'], 'medium'),
      mealCategory: _extractChoice(answers['meal_category'], 'meal'),
      failOpen: false,
    );
  }

  static bool _parseBool(dynamic val) {
    if (val is bool) return val;
    if (val is num) return val.toDouble() >= 0.5;
    if (val is String) {
      final lower = val.toLowerCase().trim();
      return lower == 'true' || lower == 'yes' || lower == 'si' || lower == '1';
    }
    return true;
  }

  static String _parseString(dynamic val, String fallback) {
    if (val is String && val.trim().isNotEmpty) return val.trim().toLowerCase();
    return fallback;
  }

  static String _extractChoice(dynamic answer, String fallback) {
    if (answer is! Map<String, dynamic>) return fallback;
    final direct = answer['choice'] ?? answer['value'];
    if (direct is String && direct.trim().isNotEmpty) {
      return direct.trim().toLowerCase();
    }
    final probs = answer['probabilities'];
    if (probs is Map<String, dynamic> && probs.isNotEmpty) {
      String? bestKey;
      double bestScore = -1.0;
      for (final entry in probs.entries) {
        final score = (entry.value is num) ? (entry.value as num).toDouble() : -1.0;
        if (score > bestScore) {
          bestScore = score;
          bestKey = entry.key;
        }
      }
      if (bestKey != null && bestKey.trim().isNotEmpty) {
        return bestKey.trim().toLowerCase();
      }
    }
    return fallback;
  }

  Map<String, dynamic> toJson() => {
        'is_food': isFood,
        'image_quality': imageQuality,
        'dish_complexity': dishComplexity,
        'meal_category': mealCategory,
        'fail_open': failOpen,
        if (reason != null) 'reason': reason,
      };

  bool get isPass => isFood && imageQuality != 'low';
  bool get shouldWarn => !isFood || imageQuality == 'low';
  String get recommendedThinkingLevel {
    switch (dishComplexity.toLowerCase().trim()) {
      case 'simple':
        return 'LOW';
      case 'medium':
        return 'MEDIUM';
      case 'complex':
      case 'high':
        return 'HIGH';
      case 'extreme':
        return 'XHIGH';
      default:
        return 'MEDIUM';
    }
  }

  @override
  String toString() =>
      'DecisionGateResult(isFood: $isFood, quality: $imageQuality, complexity: $dishComplexity, category: $mealCategory, failOpen: $failOpen)';
}

/// Hexagonal interface contract for the Decision Gate Pre-filter.
abstract class IDecisionGateService {
  Future<DecisionGateResult> evaluatePhoto({
    required Uint8List photoBytes,
    String? userNotes,
  });
}
