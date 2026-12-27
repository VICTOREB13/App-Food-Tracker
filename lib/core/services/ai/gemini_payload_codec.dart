import 'package:food_tracker/core/errors/gemini_api_exception.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';

/// Pure static payload encoding and response metadata helpers for Gemini REST v1beta.
class GeminiPayloadCodec {
  /// Supported canonical thinking levels for Gemini reasoning models.
  static const Set<String> validThinkingLevels = {
    'AUTO',
    'OFF',
    'MINIMAL',
    'LOW',
    'MEDIUM',
    'HIGH',
    'XHIGH',
  };

  /// Strips 'models/' prefix and normalizes known preview model aliases.
  static String normalizeModelId(String model) {
    final clean = model.replaceFirst(RegExp(r'^models/'), '').trim();
    if (clean.toLowerCase() == 'gemini-3.1-pro') {
      return 'gemini-3.1-pro-preview';
    }
    return clean;
  }

  /// Returns true for Gemini 3.x / 4.x models supporting `generationConfig.mediaResolution`.
  static bool supportsMediaResolution(String model) {
    final lower = normalizeModelId(model).toLowerCase();
    return lower.startsWith('gemini-3') || lower.startsWith('gemini-4');
  }

  /// Resolves a model-compatible thinkingLevel for REST generationConfig.
  /// Returns null when thinkingConfig should be omitted (e.g. OFF or unsupported).
  static String? resolveEffectiveThinkingLevel(String model, String? thinkingLevel) {
    final normalized = thinkingLevel?.toUpperCase().trim();
    if (normalized == 'OFF') return null;

    final lower = normalizeModelId(model).toLowerCase();
    if (lower.contains('lite')) return null;

    final isReasoning = lower.startsWith('gemini-3') ||
        lower.startsWith('gemini-4') ||
        lower.contains('pro') ||
        lower.contains('thinking');
    if (!isReasoning) return null;

    var level = (normalized != null && validThinkingLevels.contains(normalized) && normalized != 'AUTO')
        ? normalized
        : 'MEDIUM';
    // Only Gemini 4 frontier models accept XHIGH; clamp to HIGH on Gemini 3.x/other models.
    if (level == 'XHIGH' && !lower.startsWith('gemini-4')) {
      level = 'HIGH';
    }
    // gemini-3.8-flash and Pro variants reject MINIMAL; clamp to LOW.
    if (level == 'MINIMAL' && (lower.contains('3.8') || lower.contains('pro'))) {
      level = 'LOW';
    }
    return level;
  }

  /// Builds standard generation config with Gemini 3.x/4.x thinking and mediaResolution support.
  /// If [thinkingLevel] is 'OFF', thinkingConfig is strictly omitted.
  static Map<String, dynamic> buildGenerationConfig({
    required String model,
    String? thinkingLevel,
    double temperature = 1.0,
    int maxOutputTokens = 16384,
    String responseMimeType = 'application/json',
    Map<String, dynamic>? responseSchema,
    String? mediaResolution,
  }) {
    final config = <String, dynamic>{
      'temperature': temperature,
      'maxOutputTokens': maxOutputTokens,
      'responseMimeType': responseMimeType,
    };
    if (responseSchema != null) config['responseSchema'] = responseSchema;

    final trimmedResolution = mediaResolution?.trim();
    if (trimmedResolution != null &&
        trimmedResolution.isNotEmpty &&
        supportsMediaResolution(model)) {
      config['mediaResolution'] = trimmedResolution;
    }

    final effectiveLevel = resolveEffectiveThinkingLevel(model, thinkingLevel);
    if (effectiveLevel != null) {
      config['thinkingConfig'] = {'thinkingLevel': effectiveLevel};
    }
    return config;
  }

  /// Concatenates text parts from the first candidate in a Gemini REST response.
  static String extractText(Map<String, dynamic> json) {
    final candidates = json['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return '';
    final first = candidates.first as Map<String, dynamic>;
    final content = first['content'] as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>?;
    if (parts == null || parts.isEmpty) return '';
    final buffer = StringBuffer();
    for (final p in parts) {
      if (p is Map<String, dynamic> && p['text'] != null) {
        buffer.write(p['text']);
      }
    }
    return buffer.toString();
  }

  /// Extracts a terminal `promptFeedback.blockReason` or `candidates[0].finishReason`.
  static String? extractBlockOrFinishReason(Map<String, dynamic> json) {
    final feedback = json['promptFeedback'] ?? json['prompt_feedback'];
    if (feedback is Map) {
      final blockReason = (feedback['blockReason'] ?? feedback['block_reason'])
          ?.toString()
          .trim();
      if (blockReason != null && blockReason.isNotEmpty) {
        return blockReason.toUpperCase();
      }
    }
    final candidates = json['candidates'];
    if (candidates is List && candidates.isNotEmpty && candidates.first is Map) {
      final first = candidates.first as Map;
      final finishReason = (first['finishReason'] ?? first['finish_reason'])
          ?.toString()
          .trim();
      if (finishReason != null && finishReason.isNotEmpty) {
        return finishReason.toUpperCase();
      }
    }
    return null;
  }

  /// Throws a typed [GeminiApiException] (422) when output is empty due to token limit or safety.
  static void throwIfTerminalEmptyReason(Map<String, dynamic> json, String text) {
    if (text.trim().isNotEmpty) return;
    final reason = extractBlockOrFinishReason(json);
    if (reason == null) return;
    if (reason == 'MAX_TOKENS' || reason == 'LENGTH') {
      throw const GeminiApiException(
        statusCode: 422,
        message: 'MAX_TOKENS: output exhausted by token limit',
      );
    }
    if (reason == 'SAFETY' ||
        reason == 'RECITATION' ||
        reason == 'PROHIBITED_CONTENT' ||
        reason == 'CONTENT_FILTER' ||
        reason == 'BLOCKLIST' ||
        reason == 'SPII') {
      throw GeminiApiException(
        statusCode: 422,
        message: 'SAFETY: $reason',
      );
    }
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  /// Parses `usageMetadata` from generateContent / streamGenerateContent responses.
  static AiUsageMetrics? extractUsageMetadata(
    Map<String, dynamic> json, {
    required String model,
    required String operation,
    DateTime? timestamp,
  }) {
    final meta = json['usageMetadata'];
    if (meta is! Map<String, dynamic> || meta.isEmpty) return null;

    final promptTokens = _asInt(meta['promptTokenCount']);
    final cachedTokens = _asInt(meta['cachedContentTokenCount']);
    final candidateTokens = _asInt(meta['candidatesTokenCount']);
    final thoughtTokens = _asInt(meta['thoughtsTokenCount']);
    final totalTokens = _asInt(meta['totalTokenCount']);

    return AiUsageMetrics(
      model: normalizeModelId(model),
      operation: operation,
      promptTokenCount: promptTokens,
      cachedContentTokenCount: cachedTokens,
      candidatesTokenCount: candidateTokens,
      thoughtsTokenCount: thoughtTokens,
      totalTokenCount: totalTokens > 0 ? totalTokens : promptTokens + candidateTokens + thoughtTokens,
      localCacheHit: false,
      timestamp: timestamp ?? DateTime.now(),
    );
  }

  /// Parses `usage` from Gemini Decisions API (`POST /v1beta/decisions`) responses.
  static AiUsageMetrics? extractDecisionUsage(
    Map<String, dynamic> json, {
    required String model,
    DateTime? timestamp,
  }) {
    final usage = json['usage'];
    if (usage is! Map<String, dynamic> || usage.isEmpty) return null;

    final promptTokens = _asInt(
      usage['total_input_tokens'] ??
          usage['inputTokens'] ??
          usage['prompt_tokens'] ??
          usage['promptTokenCount'],
    );
    final cachedTokens = _asInt(
      usage['total_cached_tokens'] ??
          usage['cached_input_tokens'] ??
          usage['cachedContentTokenCount'],
    );
    final outputTokens = _asInt(
      usage['total_output_tokens'] ??
          usage['outputTokens'] ??
          usage['candidates_token_count'] ??
          usage['candidatesTokenCount'],
    );
    final totalTokens = _asInt(usage['total_tokens'] ?? usage['totalTokenCount']);

    return AiUsageMetrics(
      model: normalizeModelId(model),
      operation: 'decision_gate',
      promptTokenCount: promptTokens,
      cachedContentTokenCount: cachedTokens,
      candidatesTokenCount: outputTokens,
      totalTokenCount: totalTokens > 0 ? totalTokens : promptTokens + outputTokens,
      localCacheHit: false,
      timestamp: timestamp ?? DateTime.now(),
    );
  }
}
