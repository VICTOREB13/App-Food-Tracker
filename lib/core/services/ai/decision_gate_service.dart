import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

export 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';

/// Pre-gate decision service using 'gemini-decision-1' via POST /v1beta/decisions.
/// Evaluates a 768px photo against 4 typed questions: is_food, image_quality, dish_complexity, meal_category.
/// Enforces strict BYOK and fails open on timeout (>5000ms) or network drops.
class DecisionGateService implements IDecisionGateService {
  final GeminiRestClient _restClient;
  final SecureStorageService _secureStorage;
  final ImageProcessingService _imageProcessor;

  static const String decisionModel = 'gemini-decision-1';
  static const Duration timeoutDuration = Duration(milliseconds: 5000);
  static const int _compactJpegMaxBytes = 220 * 1024;

  static const Map<String, dynamic> _decisionQuestions = {
    'is_food': {
      'type': 'noul',
      'instructions': 'Does this image clearly show food or a beverage intended for human consumption?',
    },
    'image_quality': {
      'type': 'choice',
      'instructions': 'Evaluate the visual clarity, framing, and lighting quality of the food photo.',
      'criteria': {
        'high': 'Sharp focus, well-lit, food clearly visible without severe occlusion.',
        'medium': 'Usable clarity with minor blur, dim lighting, or partial occlusion.',
        'low': 'Severely blurry, too dark, out of frame, or unrecognizable food.',
      },
    },
    'dish_complexity': {
      'type': 'choice',
      'instructions': 'Classify the culinary complexity and number of distinct ingredients in the dish.',
      'criteria': {
        'simple': '1-2 clearly separated basic ingredients or single item.',
        'medium': '3-4 distinct ingredients or standard home-cooked meal.',
        'complex': '5+ mixed ingredients, layered sauces, stews, or dense recipes.',
        'extreme': 'Banquet, multi-dish spread, or heavily occluded dense casserole.',
      },
    },
    'meal_category': {
      'type': 'choice',
      'instructions': 'Classify the most likely meal category shown in the photo.',
      'criteria': {
        'breakfast': 'Morning meal, eggs, toast, cereal, pastries, or coffee.',
        'lunch': 'Midday main plate or balanced meal.',
        'dinner': 'Evening main meal.',
        'snack': 'Light snack, fruit, dessert, or single beverage.',
      },
    },
  };

  DecisionGateService({
    GeminiRestClient? restClient,
    SecureStorageService? secureStorage,
    ImageProcessingService? imageProcessor,
  })  : _restClient = restClient ?? GeminiRestClient.instance,
        _secureStorage = secureStorage ?? SecureStorageService.instance,
        _imageProcessor = imageProcessor ?? ImageProcessingService.instance;

  static final DecisionGateService instance = DecisionGateService();

  @override
  Future<DecisionGateResult> evaluatePhoto({
    required Uint8List photoBytes,
    String? userNotes,
  }) async {
    final apiKey = await _secureStorage.getGeminiApiKey();
    if (apiKey == null || apiKey.trim().isEmpty) {
      debugPrint('DecisionGateService: API key not configured, failing open');
      return DecisionGateResult.failOpen(
        reason: 'API Key de Gemini no configurada. Configúrala en Ajustes.',
      );
    }

    try {
      final preparedBytes = await _ensureMax768(photoBytes);
      final base64Image = base64Encode(preparedBytes);
      final payload = _buildDecisionsPayload(base64Image: base64Image, userNotes: userNotes);

      final response = await _restClient
          .postDecision(
            apiKey: apiKey.trim(),
            body: payload,
            model: decisionModel,
            timeout: timeoutDuration,
          )
          .timeout(timeoutDuration);

      return _parseDecisionResponse(response);
    } on TimeoutException {
      debugPrint('DecisionGateService: Timed out (>5000ms), failing open');
      return DecisionGateResult.failOpen(reason: 'Tiempo de evaluación excedido (>5.0s).');
    } catch (e) {
      debugPrint('DecisionGateService: Error evaluating photo ($e), failing open');
      return DecisionGateResult.failOpen(reason: e.toString());
    }
  }

  Future<Uint8List> _ensureMax768(Uint8List bytes) async {
    if (_isCompactJpeg(bytes)) return bytes;
    try {
      return await _imageProcessor.compressAndResizeAsync(
        bytes,
        targetMaxDimension: 768,
        quality: 85,
      );
    } catch (_) {
      return bytes;
    }
  }

  static bool _isCompactJpeg(Uint8List bytes) {
    return bytes.lengthInBytes > 4 &&
        bytes.lengthInBytes <= _compactJpegMaxBytes &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8;
  }

  Map<String, dynamic> _buildDecisionsPayload({
    required String base64Image,
    String? userNotes,
  }) {
    final input = <Map<String, dynamic>>[
      {
        'type': 'image',
        'mimeType': 'image/jpeg',
        'data': base64Image,
      },
      if (userNotes != null && userNotes.trim().isNotEmpty)
        {
          'type': 'text',
          'text': 'Contexto del usuario: "${userNotes.trim()}".',
        },
    ];
    return {
      'model': decisionModel,
      'input': input,
      'questions': _decisionQuestions,
    };
  }

  DecisionGateResult _parseDecisionResponse(Map<String, dynamic> response) {
    try {
      final answers = response['answers'];
      if (answers is Map<String, dynamic> && answers.isNotEmpty) {
        return DecisionGateResult.fromDecisionsAnswers(answers);
      }
      if (response.containsKey('is_food') || response.containsKey('isFood')) {
        return DecisionGateResult.fromJson(response);
      }
      final candidates = response['candidates'] as List<dynamic>?;
      if (candidates != null && candidates.isNotEmpty) {
        final content = candidates.first['content'] as Map<String, dynamic>?;
        final parts = content?['parts'] as List<dynamic>?;
        if (parts != null && parts.isNotEmpty) {
          final text = parts.first['text'] as String?;
          if (text != null && text.trim().isNotEmpty) {
            var cleaned = text.trim();
            final fenceMatch = RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```').firstMatch(cleaned);
            if (fenceMatch != null) {
              cleaned = fenceMatch.group(1)!.trim();
            } else {
              final firstBrace = cleaned.indexOf('{');
              final lastBrace = cleaned.lastIndexOf('}');
              if (firstBrace != -1 && lastBrace != -1 && lastBrace > firstBrace) {
                cleaned = cleaned.substring(firstBrace, lastBrace + 1).trim();
              }
            }
            final decoded = jsonDecode(cleaned) as Map<String, dynamic>;
            return DecisionGateResult.fromJson(decoded);
          }
        }
      }
      return DecisionGateResult.failOpen(reason: 'Respuesta de decisión vacía o sin respuestas');
    } catch (e) {
      debugPrint('DecisionGateService: Fallback parsing JSON: $e');
      return DecisionGateResult.failOpen(reason: 'Respuesta de decisión no interpretable');
    }
  }
}
