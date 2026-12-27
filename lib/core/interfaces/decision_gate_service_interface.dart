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
  final double? confidence;

  const DecisionGateResult({
    required this.isFood,
    required this.imageQuality,
    required this.dishComplexity,
    required this.mealCategory,
    this.failOpen = false,
    this.reason,
    this.confidence,
  });

  /// Deterministic fail-open constructor on network timeout (>8000ms), error, or missing BYOK key.
  factory DecisionGateResult.failOpen({String? reason}) => DecisionGateResult(
        isFood: true,
        imageQuality: 'high',
        dishComplexity: 'medium',
        mealCategory: 'other',
        failOpen: true,
        reason: reason,
      );

  factory DecisionGateResult.fromJson(Map<String, dynamic> json) {
    return DecisionGateResult(
      isFood: _parseBool(json['is_food'] ?? json['isFood'] ?? true),
      imageQuality: _parseString(json['image_quality'] ?? json['imageQuality'], 'high'),
      dishComplexity: _parseString(json['dish_complexity'] ?? json['dishComplexity'], 'medium'),
      mealCategory: _parseString(json['meal_category'] ?? json['mealCategory'], 'other'),
      failOpen: false,
    );
  }

  /// Parses the official Gemini Decisions API (`POST /v1beta/decisions`) `answers` map.
  factory DecisionGateResult.fromDecisionsAnswers(Map<String, dynamic> answers) {
    final isFoodAns = answers['is_food'];
    bool isFood = true;
    double? confidence;
    if (isFoodAns is Map<String, dynamic>) {
      final raw = isFoodAns['noul'] ??
          isFoodAns['probability'] ??
          isFoodAns['score'] ??
          isFoodAns['value'];
      if (raw is num) {
        final probability = raw.toDouble();
        isFood = probability >= 0.5;
        confidence = probability;
      } else if (raw is String) {
        final parsed = double.tryParse(raw.trim());
        if (parsed != null) {
          isFood = parsed >= 0.5;
          confidence = parsed;
        } else {
          isFood = _parseBool(raw);
        }
      } else if (raw != null) {
        isFood = _parseBool(raw);
      }
      final explicitConfidence = isFoodAns['confidence'];
      if (explicitConfidence is num) {
        confidence = explicitConfidence.toDouble();
      }
    }

    return DecisionGateResult(
      isFood: isFood,
      imageQuality: _extractChoice(answers['image_quality'], 'high'),
      dishComplexity: _extractChoice(answers['dish_complexity'], 'medium'),
      mealCategory: _extractChoice(answers['meal_category'], 'other'),
      failOpen: false,
      confidence: confidence,
    );
  }

  /// Extracts a numeric score from a `type: 'score'` Decisions API answer payload.
  static double? extractScore(dynamic answer) {
    if (answer is num) return answer.toDouble();
    if (answer is! Map<String, dynamic>) return null;
    final raw = answer['score'] ?? answer['value'] ?? answer['probability'];
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim());
    return null;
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
    final directChoice = answer['choice'];
    if (directChoice is String && directChoice.trim().isNotEmpty) {
      return directChoice.trim().toLowerCase();
    }
    final selected = answer['selected_option'] ?? answer['selectedOption'];
    if (selected is String && selected.trim().isNotEmpty) {
      return selected.trim().toLowerCase();
    }
    final probs = answer['probabilities'];
    if (probs is Map<String, dynamic> && probs.isNotEmpty) {
      String? bestKey;
      double bestScore = -double.infinity;
      for (final entry in probs.entries) {
        if (entry.value is! num) continue;
        final score = (entry.value as num).toDouble();
        if (score > bestScore) {
          bestScore = score;
          bestKey = entry.key;
        }
      }
      if (bestKey != null && bestKey.trim().isNotEmpty) {
        return bestKey.trim().toLowerCase();
      }
    }
    final directValue = answer['value'];
    if (directValue is String && directValue.trim().isNotEmpty) {
      return directValue.trim().toLowerCase();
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
        if (confidence != null) 'confidence': confidence,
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
