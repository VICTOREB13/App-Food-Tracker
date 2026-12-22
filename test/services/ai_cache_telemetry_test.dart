import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';

void main() {
  group('AiCacheTelemetry Unit Tests', () {
    test('zero-division guards return 0.0 on empty telemetry', () {
      final telemetry = AiCacheTelemetry(maxWindowSize: 5);

      expect(telemetry.localCacheHits, equals(0));
      expect(telemetry.localCacheMisses, equals(0));
      expect(telemetry.localCacheHitRatePercent, equals(0.0));
      expect(telemetry.remoteCacheHitRatePercent, equals(0.0));
      expect(telemetry.totalPromptTokens, equals(0));
      expect(telemetry.totalCachedPromptTokens, equals(0));
      expect(telemetry.totalCandidatesTokens, equals(0));
      expect(telemetry.totalThoughtsTokens, equals(0));

      final emptyMetric = AiUsageMetrics(
        model: 'gemini-3.8-flash',
        operation: 'meal_photo',
        timestamp: DateTime(2026, 12, 22),
      );
      expect(emptyMetric.remoteCacheHitRatio, equals(0.0));
    });

    test('computes local and remote cache hit rates accurately', () {
      final telemetry = AiCacheTelemetry(maxWindowSize: 10);
      telemetry.recordLocalCacheMiss();
      telemetry.recordLocalCacheHit(model: 'gemini-3.8-flash', operation: 'meal_photo');
      telemetry.recordLocalCacheMiss();
      telemetry.recordLocalCacheHit(model: 'gemini-3.8-flash', operation: 'diet_advisor');

      telemetry.recordRemoteUsage(AiUsageMetrics(
        model: 'gemini-3.8-flash',
        operation: 'meal_photo',
        promptTokenCount: 1000,
        cachedContentTokenCount: 250,
        candidatesTokenCount: 200,
        thoughtsTokenCount: 50,
        totalTokenCount: 1250,
        timestamp: DateTime(2026, 12, 22),
      ));

      expect(telemetry.localCacheHits, equals(2));
      expect(telemetry.localCacheMisses, equals(2));
      expect(telemetry.localCacheHitRatePercent, equals(50.0));
      expect(telemetry.totalPromptTokens, equals(1000));
      expect(telemetry.totalCachedPromptTokens, equals(250));
      expect(telemetry.totalCandidatesTokens, equals(200));
      expect(telemetry.totalThoughtsTokens, equals(50));
      expect(telemetry.remoteCacheHitRatePercent, equals(25.0));

      final summary = telemetry.toSummaryMap();
      expect(summary['local_cache_hit_rate_percent'], equals(50.0));
      expect(summary['remote_cache_hit_rate_percent'], equals(25.0));
      expect(summary['sample_count'], equals(3));
    });

    test('evicts oldest samples past maxWindowSize and reset clears counters', () {
      final telemetry = AiCacheTelemetry(maxWindowSize: 2);
      final ts = DateTime(2026, 12, 22);

      telemetry.recordRemoteUsage(AiUsageMetrics(
        model: 'm1',
        operation: 'op1',
        promptTokenCount: 100,
        cachedContentTokenCount: 10,
        timestamp: ts,
      ));
      telemetry.recordRemoteUsage(AiUsageMetrics(
        model: 'm2',
        operation: 'op2',
        promptTokenCount: 200,
        cachedContentTokenCount: 100,
        timestamp: ts,
      ));
      telemetry.recordRemoteUsage(AiUsageMetrics(
        model: 'm3',
        operation: 'op3',
        promptTokenCount: 300,
        cachedContentTokenCount: 150,
        timestamp: ts,
      ));

      expect(telemetry.recentSamples, hasLength(2));
      expect(telemetry.recentSamples.first.model, equals('m2'));
      expect(telemetry.recentSamples.last.model, equals('m3'));
      expect(telemetry.totalPromptTokens, equals(500));
      expect(telemetry.totalCachedPromptTokens, equals(250));
      expect(telemetry.remoteCacheHitRatePercent, equals(50.0));

      telemetry.reset();
      expect(telemetry.recentSamples, isEmpty);
      expect(telemetry.localCacheHits, equals(0));
      expect(telemetry.localCacheMisses, equals(0));
      expect(telemetry.totalPromptTokens, equals(0));
    });
  });
}
