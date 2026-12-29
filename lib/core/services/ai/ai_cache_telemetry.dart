import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/services/platform/local_telemetry_service.dart';

/// Immutable token and cache usage snapshot for a single AI inference call.
@immutable
class AiUsageMetrics {
  final String model;
  final String operation;
  final int promptTokenCount;
  final int cachedContentTokenCount;
  final int candidatesTokenCount;
  final int thoughtsTokenCount;
  final int totalTokenCount;
  final bool localCacheHit;
  final DateTime timestamp;

  const AiUsageMetrics({
    required this.model,
    required this.operation,
    this.promptTokenCount = 0,
    this.cachedContentTokenCount = 0,
    this.candidatesTokenCount = 0,
    this.thoughtsTokenCount = 0,
    this.totalTokenCount = 0,
    this.localCacheHit = false,
    required this.timestamp,
  });

  /// Fraction of prompt tokens served from Gemini implicit/explicit cache (`0.0..1.0`).
  double get remoteCacheHitRatio {
    if (promptTokenCount <= 0) return 0.0;
    final ratio = cachedContentTokenCount / promptTokenCount;
    return ratio.clamp(0.0, 1.0);
  }

  Map<String, dynamic> toMap() => {
        'model': model,
        'operation': operation,
        'prompt_token_count': promptTokenCount,
        'cached_content_token_count': cachedContentTokenCount,
        'candidates_token_count': candidatesTokenCount,
        'thoughts_token_count': thoughtsTokenCount,
        'total_token_count': totalTokenCount,
        'remote_cache_hit_ratio': remoteCacheHitRatio,
        'local_cache_hit': localCacheHit,
        'timestamp': timestamp.toIso8601String(),
      };
}

/// Bounded in-memory telemetry collector for Gemini `usageMetadata` and local cache hits.
class AiCacheTelemetry {
  static final AiCacheTelemetry instance = AiCacheTelemetry();

  final int maxWindowSize;
  final Queue<AiUsageMetrics> _samples = Queue<AiUsageMetrics>();
  int _localCacheHits = 0;
  int _localCacheMisses = 0;

  AiCacheTelemetry({this.maxWindowSize = 100}) : assert(maxWindowSize > 0);

  void _enqueue(AiUsageMetrics metrics) {
    _samples.addLast(metrics);
    while (_samples.length > maxWindowSize) {
      _samples.removeFirst();
    }
  }

  void recordRemoteUsage(AiUsageMetrics metrics) {
    _enqueue(metrics);
    if (identical(this, instance)) {
      LocalTelemetryService.instance.record(
        kind: LocalTelemetryService.kindForOperation(metrics.operation),
        source: metrics.localCacheHit ? 'cache_hit_l1' : 'remote_api',
        model: metrics.model,
        cachedTokens: metrics.cachedContentTokenCount,
        outputTokens: metrics.candidatesTokenCount,
      );
    }
  }

  void recordLocalCacheHit({
    required String model,
    required String operation,
    bool emitLocalTelemetry = true,
  }) {
    _localCacheHits++;
    _enqueue(
      AiUsageMetrics(
        model: model,
        operation: operation,
        localCacheHit: true,
        timestamp: DateTime.now(),
      ),
    );
    if (emitLocalTelemetry && identical(this, instance)) {
      LocalTelemetryService.instance.record(
        kind: LocalTelemetryService.kindForOperation(operation),
        source: 'cache_hit_l1',
        model: model,
      );
    }
  }

  void recordLocalCacheMiss() {
    _localCacheMisses++;
  }

  int get localCacheHits => _localCacheHits;
  int get localCacheMisses => _localCacheMisses;

  double get localCacheHitRatePercent {
    final total = _localCacheHits + _localCacheMisses;
    if (total == 0) return 0.0;
    return (_localCacheHits * 100.0) / total;
  }

  int get totalPromptTokens => _samples.fold<int>(0, (sum, m) => sum + m.promptTokenCount);

  int get totalCachedPromptTokens =>
      _samples.fold<int>(0, (sum, m) => sum + m.cachedContentTokenCount);

  int get totalCandidatesTokens => _samples.fold<int>(0, (sum, m) => sum + m.candidatesTokenCount);

  int get totalThoughtsTokens => _samples.fold<int>(0, (sum, m) => sum + m.thoughtsTokenCount);

  double get remoteCacheHitRatePercent {
    final promptTokens = totalPromptTokens;
    if (promptTokens == 0) return 0.0;
    return (totalCachedPromptTokens * 100.0) / promptTokens;
  }

  List<AiUsageMetrics> get recentSamples => List<AiUsageMetrics>.unmodifiable(_samples);

  Map<String, dynamic> toSummaryMap() => {
        'window_size': maxWindowSize,
        'sample_count': _samples.length,
        'local_cache_hits': _localCacheHits,
        'local_cache_misses': _localCacheMisses,
        'local_cache_hit_rate_percent': localCacheHitRatePercent,
        'total_prompt_tokens': totalPromptTokens,
        'total_cached_prompt_tokens': totalCachedPromptTokens,
        'total_candidates_tokens': totalCandidatesTokens,
        'total_thoughts_tokens': totalThoughtsTokens,
        'remote_cache_hit_rate_percent': remoteCacheHitRatePercent,
      };

  @visibleForTesting
  void reset() {
    _samples.clear();
    _localCacheHits = 0;
    _localCacheMisses = 0;
  }
}
