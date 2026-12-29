import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';
import 'package:food_tracker/core/services/ai/ai_persistent_cache.dart';
import 'package:food_tracker/core/services/ai/decision_gate_reason.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/media/image_processing_service.dart';
import 'package:food_tracker/core/services/media/jpeg_header_reader.dart';

export 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';

/// Pre-gate decision service using 'gemini-decision-2' via POST /v1beta/decisions.
/// Evaluates a 512px photo against 4 typed questions: is_food, image_quality, dish_complexity, meal_category.
/// Enforces strict BYOK and fails open on timeout (>8000ms) or network drops.
class DecisionGateService implements IDecisionGateService {
  final GeminiRestClient _restClient;
  final SecureStorageService _secureStorage;
  final ImageProcessingService _imageProcessor;
  final AiPersistentCache _persistentCache;

  static const String decisionModel = 'gemini-decision-2';
  static const String promptVersion = 'v1';
  static const Duration timeoutDuration = Duration(milliseconds: 8000);
  static const int _compactJpegMaxBytes = 64 * 1024;
  static const String _defaultResolution = 'low';

  static const Map<String, dynamic> _decisionQuestions = {
    'is_food': {
      'type': 'noul',
      'instructions':
          'Does this image clearly show food, a meal, ingredients, or a beverage intended for human consumption?',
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
        'medium': '3-4 clearly separated ingredients with minimal sauce or overlap.',
        'complex':
            '5+ ingredients, mixed dishes, stews, sauces, or filled/occluded foods (e.g. stuffed breads, sandwiches, pasta with sauce).',
        'extreme': 'Banquet, multi-dish spread, or heavily occluded dense casserole.',
        'other': 'Not food, unrecognizable, or impossible to determine dish complexity.',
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
        'other': 'Not food, raw ingredient, beverage only, or indeterminate meal type.',
      },
    },
  };

  DecisionGateService({
    GeminiRestClient? restClient,
    SecureStorageService? secureStorage,
    ImageProcessingService? imageProcessor,
    AiPersistentCache? persistentCache,
  })  : _restClient = restClient ?? GeminiRestClient.instance,
        _secureStorage = secureStorage ?? SecureStorageService.instance,
        _imageProcessor = imageProcessor ?? ImageProcessingService.instance,
        _persistentCache = persistentCache ?? AiPersistentCache.instance;

  static final DecisionGateService instance = DecisionGateService();

  @override
  Future<DecisionGateResult> evaluatePhoto({
    required Uint8List photoBytes,
    String? userNotes,
    Uint8List? gateImageBytes,
    String? gateImagePath,
  }) async {
    final cacheKey = AiPersistentCache.buildHashKey('decision_gate', [
      decisionModel,
      promptVersion,
      sha256Hex(photoBytes),
      (userNotes ?? '').trim(),
    ]);
    final cached = await _persistentCache.getJson(cacheKey);
    if (cached is Map<String, dynamic>) {
      final restored = DecisionGateResult.fromJson(cached);
      if (!restored.failOpen) return restored;
    }

    final apiKey = await _secureStorage.getGeminiApiKey();
    if (apiKey == null || apiKey.trim().isEmpty) {
      debugPrint('DecisionGateService: API key not configured, failing open');
      return DecisionGateResult.failOpen(reason: DecisionGateReason.missingApiKey);
    }

    try {
      final preparedBytes = await _resolveGateBytes(
        photoBytes: photoBytes,
        gateImageBytes: gateImageBytes,
        gateImagePath: gateImagePath,
      );
      final mimeType = _detectImageMimeType(preparedBytes);
      final base64Image = base64Encode(preparedBytes);
      final payload = _buildDecisionsPayload(
        base64Image: base64Image,
        mimeType: mimeType,
        userNotes: userNotes,
      );

      final response = await _restClient.postDecision(
        apiKey: apiKey.trim(),
        body: payload,
        model: decisionModel,
        timeout: timeoutDuration,
      );

      final result = _parseDecisionResponse(response);
      if (!result.failOpen) {
        await _persistentCache.putJson(
          cacheKey: cacheKey,
          namespace: 'decision_gate',
          value: result.toJson(),
          modelId: decisionModel,
          promptVersion: promptVersion,
          ttl: AiPersistentCache.decisionGateTtl,
        );
      }
      return result;
    } on TimeoutException {
      debugPrint('DecisionGateService: [${DecisionGateReason.timeout}] exceeded ${timeoutDuration.inMilliseconds}ms');
      return DecisionGateResult.failOpen(reason: DecisionGateReason.timeout);
    } catch (e) {
      final code = DecisionGateReason.classifyError(e);
      debugPrint('DecisionGateService: [$code] $e');
      return DecisionGateResult.failOpen(reason: code);
    }
  }

  static bool _isMax512UprightJpeg(Uint8List bytes) {
    final info = JpegHeaderReader.read(bytes);
    return info != null && info.isUpright && info.width <= 512 && info.height <= 512;
  }

  Future<Uint8List> _resolveGateBytes({
    required Uint8List photoBytes,
    Uint8List? gateImageBytes,
    String? gateImagePath,
  }) async {
    if (gateImageBytes != null && gateImageBytes.isNotEmpty) {
      return _isMax512UprightJpeg(gateImageBytes)
          ? gateImageBytes
          : _ensureMax512(gateImageBytes);
    }
    final cleanPath = gateImagePath?.trim() ?? '';
    if (cleanPath.isNotEmpty) {
      try {
        final file = File(cleanPath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty) {
            return _isMax512UprightJpeg(bytes) ? bytes : await _ensureMax512(bytes);
          }
        }
      } catch (_) {}
    }
    return _ensureMax512(photoBytes);
  }

  Future<Uint8List> _ensureMax512(Uint8List bytes) async {
    if (JpegHeaderReader.isCompactUprightJpeg(
      bytes,
      maxDimension: 512,
      maxBytes: _compactJpegMaxBytes,
    )) {
      return bytes;
    }
    try {
      return await _imageProcessor.compressAndResizeAsync(
        bytes,
        targetMaxDimension: 512,
        quality: 70,
      );
    } catch (_) {
      return bytes;
    }
  }

  static String _detectImageMimeType(Uint8List bytes) {
    if (bytes.lengthInBytes >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.lengthInBytes >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    if (bytes.lengthInBytes >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      return 'image/jpeg';
    }
    return 'image/jpeg';
  }

  Map<String, dynamic> _buildDecisionsPayload({
    required String base64Image,
    String mimeType = 'image/jpeg',
    String? userNotes,
  }) {
    final input = <Map<String, dynamic>>[
      {
        'type': 'image',
        'mime_type': mimeType,
        'data': base64Image,
        'resolution': _defaultResolution,
      },
      if (userNotes != null && userNotes.trim().isNotEmpty)
        {
          'type': 'text',
          'text': 'User context: "${userNotes.trim()}".',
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
      final promptFeedback = response['prompt_feedback'];
      if (promptFeedback is Map && (answers is! Map || answers.isEmpty)) {
        final blockReason = (promptFeedback['block_reason'] ?? promptFeedback['blockReason'])
            ?.toString()
            .trim();
        if (blockReason != null && blockReason.isNotEmpty) {
          debugPrint('DecisionGateService: [${DecisionGateReason.blocked}] $blockReason');
          return DecisionGateResult.failOpen(reason: DecisionGateReason.blocked);
        }
      }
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
      return DecisionGateResult.failOpen(reason: DecisionGateReason.emptyResponse);
    } catch (e) {
      debugPrint('DecisionGateService: [${DecisionGateReason.parseError}] $e');
      return DecisionGateResult.failOpen(reason: DecisionGateReason.parseError);
    }
  }
}
