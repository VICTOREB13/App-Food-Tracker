import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_persistent_cache.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/vision_cache_helper.dart';
import 'package:food_tracker/core/services/platform/local_telemetry_service.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:path/path.dart' as p;

class _FakePersistentCache extends Fake implements AiPersistentCache {
  final Map<String, String> store = {};

  @override
  Future<String?> getString(String cacheKey, {DateTime? now}) async => store[cacheKey];

  @override
  Future<void> putJson({
    required String cacheKey,
    required String namespace,
    required Object value,
    required String modelId,
    String promptVersion = 'v1',
    required Duration ttl,
    DateTime? now,
  }) async {
    store[cacheKey] = json.encode(value);
  }
}

void main() {
  late Directory tempDir;
  late LocalTelemetryService service;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('telemetry_unit_');
    service = LocalTelemetryService(
      directoryProvider: () => tempDir,
      persistDebounce: const Duration(milliseconds: 20),
    );
  });

  tearDown(() {
    service.disposeForTesting();
    LocalTelemetryService.resetInstance();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('LocalTelemetryService boundary and contract', () {
    test('retains only latest 250 events when 300 are recorded', () {
      for (var i = 0; i < 300; i++) {
        service.record(
          kind: 'vision',
          source: 'remote_api',
          latencyMs: i,
          model: 'gemini-2.5-flash',
        );
      }

      expect(service.events.length, equals(250));
      expect(service.events.first.latencyMs, equals(50));
      expect(service.events.last.latencyMs, equals(299));
      expect(service.summarize().totalEvents, equals(250));
    });

    test('normalizes unknown kind and source to allowed values', () {
      service.record(
        kind: 'AIzaSySecretKind99999',
        source: 'Bearer sk-secret-token',
        latencyMs: -42,
        cachedTokens: -5,
        outputTokens: -1,
      );

      final ev = service.events.single;
      expect(LocalTelemetryService.allowedKinds.contains(ev.kind), isTrue);
      expect(LocalTelemetryService.allowedSources.contains(ev.source), isTrue);
      expect(ev.kind, equals('vision'));
      expect(ev.source, equals('error'));
      expect(ev.latencyMs, equals(0));
      expect(ev.cachedTokens, equals(0));
      expect(ev.outputTokens, equals(0));
    });

    test('TelemetryEvent JSON round-trip preserves sanitized fields', () {
      final ts = DateTime.utc(2026, 12, 29, 12, 0, 0);
      final original = TelemetryEvent(
        kind: 'stt',
        source: 'cache_hit_l2',
        latencyMs: 18,
        model: 'gemini-2.5-flash',
        cachedTokens: 120,
        outputTokens: 45,
        fallbackReason: 'retry_after_timeout',
        timestamp: ts,
      );

      final restored = TelemetryEvent.fromJson(original.toJson());
      expect(restored, isNotNull);
      expect(restored!.kind, equals('stt'));
      expect(restored.source, equals('cache_hit_l2'));
      expect(restored.latencyMs, equals(18));
      expect(restored.model, equals('gemini-2.5-flash'));
      expect(restored.cachedTokens, equals(120));
      expect(restored.outputTokens, equals(45));
      expect(restored.fallbackReason, equals('retry_after_timeout'));
      expect(restored.timestamp, equals(ts));
    });

    test('supports setMockInstance and resetInstance lifecycle', () {
      LocalTelemetryService.setMockInstance(service);
      expect(identical(LocalTelemetryService.instance, service), isTrue);
      LocalTelemetryService.resetInstance();
      expect(identical(LocalTelemetryService.instance, service), isFalse);
    });
  });

  group('LocalTelemetryService happy path and persistence', () {
    test('computes accurate summary hit rate and average latency', () {
      service.record(kind: 'vision', source: 'cache_hit_l1', latencyMs: 2);
      service.record(kind: 'vision', source: 'cache_hit_l2', latencyMs: 10);
      service.record(kind: 'vision', source: 'dhash_reuse', latencyMs: 4);
      service.record(kind: 'barcode', source: 'local_offline', latencyMs: 14);
      service.record(kind: 'vision', source: 'remote_api', latencyMs: 90);
      service.record(kind: 'db', source: 'error', latencyMs: 30);

      final summary = service.summarize();
      expect(summary.totalEvents, equals(6));
      expect(summary.cacheHits, equals(3));
      expect(summary.localOfflineHits, equals(1));
      expect(summary.remoteCalls, equals(1));
      expect(summary.errors, equals(1));
      expect(summary.hitRatePercent, closeTo(50.0, 0.01));
      expect(summary.avgLatencyMs, closeTo(25.0, 0.01));
    });

    test('persists JSON via flush, reloads cleanly, and clears disk file', () async {
      service.record(
        kind: 'ocr',
        source: 'remote_api',
        latencyMs: 220,
        model: 'gemini-2.5-flash',
        cachedTokens: 300,
        outputTokens: 80,
      );
      service.record(
        kind: 'db',
        source: 'local_offline',
        latencyMs: 5,
      );
      await service.flush();

      final file = File(p.join(tempDir.path, LocalTelemetryService.fileName));
      expect(file.existsSync(), isTrue);

      final reloaded = LocalTelemetryService(directoryProvider: () => tempDir);
      addTearDown(reloaded.disposeForTesting);
      await reloaded.load();

      expect(reloaded.events.length, equals(2));
      expect(reloaded.events.first.kind, equals('ocr'));
      expect(reloaded.events.first.cachedTokens, equals(300));
      expect(reloaded.events.last.source, equals('local_offline'));

      await service.clear();
      expect(service.events, isEmpty);
      expect(service.summarize().totalEvents, equals(0));

      final afterClear = LocalTelemetryService(directoryProvider: () => tempDir);
      addTearDown(afterClear.disposeForTesting);
      await afterClear.load();
      expect(afterClear.events, isEmpty);
    });

    test('exportSanitizedJson emits valid structured JSON', () {
      service.record(kind: 'search', source: 'local_offline', latencyMs: 12);
      final decoded = json.decode(service.exportSanitizedJson()) as Map<String, dynamic>;
      expect(decoded['schema_version'], equals(1));
      expect(decoded['capacity'], equals(250));
      final summary = decoded['summary'] as Map<String, dynamic>;
      expect(summary['total_events'], equals(1));
      expect(summary['local_offline_hits'], equals(1));
      final events = decoded['events'] as List<dynamic>;
      expect(events.length, equals(1));
    });
  });

  group('LocalTelemetryService sanitization and resilience invariants', () {
    test('redacts API keys, bearer tokens, URLs, emails, paths, and truncates long text', () {
      service.record(
        kind: 'vision',
        source: 'error',
        model: 'models/gemini-2.5-flash?key=AIzaSyDummySecret1234567890',
        fallbackReason:
            'Bearer eyJhbGciOiJIUzI1NiJ9 sk-test12345 https://api.example.com/v1?token=xyz '
            'user@example.com /data/user/0/app/photo.jpg C:\\Users\\dev\\meal.png '
            '${'x' * 120}',
      );

      final exported = service.exportSanitizedJson();
      expect(exported.contains('AIzaSyDummySecret1234567890'), isFalse);
      expect(exported.contains('eyJhbGciOiJIUzI1NiJ9'), isFalse);
      expect(exported.contains('sk-test12345'), isFalse);
      expect(exported.contains('token=xyz'), isFalse);
      expect(exported.contains('user@example.com'), isFalse);
      expect(exported.contains('/data/user/0/app/photo.jpg'), isFalse);
      expect(exported.contains('C:\\\\Users\\\\dev\\\\meal.png'), isFalse);

      final ev = service.events.single;
      expect(ev.model!.length, lessThanOrEqualTo(LocalTelemetryService.maxModelLength));
      expect(ev.fallbackReason!.length, lessThanOrEqualTo(LocalTelemetryService.maxReasonLength));
      expect(ev.fallbackReason!.contains('[REDACTED]'), isTrue);
    });

    test('empty buffer returns zeroed summary and failing directory never throws', () async {
      final summary = service.summarize();
      expect(summary.totalEvents, equals(0));
      expect(summary.hitRatePercent, equals(0));
      expect(summary.avgLatencyMs, equals(0));

      final broken = LocalTelemetryService(
        directoryProvider: () => throw const FileSystemException('disk unavailable'),
      );
      addTearDown(broken.disposeForTesting);
      broken.record(kind: 'db', source: 'error', latencyMs: 1);
      await broken.flush();
      await broken.load();
      await broken.clear();
      expect(broken.events, isEmpty);
    });

    test('AiCacheTelemetry and VisionCacheHelper hooks emit once on singleton only', () async {
      LocalTelemetryService.setMockInstance(service);
      AiCacheTelemetry.instance.reset();
      final l1 = AiResponseCache();
      final l2 = _FakePersistentCache();
      final sample = MealAnalysisResult(
        dishName: 'Rice bowl',
        items: [
          FoodItem(name: 'Rice', estimatedGrams: 150, calories: 195, protein: 4, carbs: 42, fat: 0.4),
        ],
        totalCalories: 195,
        totalProtein: 4,
        totalCarbs: 42,
        totalFat: 0.4,
        rawJson: '{}',
      );

      // Isolated telemetry instance must NOT pollute LocalTelemetryService.
      final isolated = AiCacheTelemetry();
      isolated.recordLocalCacheHit(model: 'gemini-2.5-flash', operation: 'meal_photo');
      expect(service.events, isEmpty);

      await VisionCacheHelper.write(
        l1: l1,
        l2: l2,
        cacheKey: 'k1',
        operation: 'meal_photo',
        model: 'gemini-2.5-flash',
        result: sample,
      );

      // L1 hit records exactly once as cache_hit_l1.
      final hitL1 = await VisionCacheHelper.read(
        l1: l1,
        l2: l2,
        telemetry: AiCacheTelemetry.instance,
        cacheKey: 'k1',
        model: 'gemini-2.5-flash',
        operation: 'meal_photo',
      );
      expect(hitL1?.totalCalories, equals(195));

      // Clear L1 -> L2 hit records exactly once as cache_hit_l2.
      final emptyL1 = AiResponseCache();
      final hitL2 = await VisionCacheHelper.read(
        l1: emptyL1,
        l2: l2,
        telemetry: AiCacheTelemetry.instance,
        cacheKey: 'k1',
        model: 'gemini-2.5-flash',
        operation: 'speech_meal',
      );
      expect(hitL2?.totalCalories, equals(195));

      // Remote usage hook on singleton records remote_api with token counts.
      AiCacheTelemetry.instance.recordRemoteUsage(
        AiUsageMetrics(
          model: 'gemini-2.5-flash',
          operation: 'label_ocr',
          promptTokenCount: 200,
          cachedContentTokenCount: 150,
          candidatesTokenCount: 60,
          timestamp: DateTime.utc(2026, 12, 29),
        ),
      );

      expect(service.events.length, equals(3));
      expect(service.events[0].source, equals('cache_hit_l1'));
      expect(service.events[0].kind, equals('vision'));
      expect(service.events[1].source, equals('cache_hit_l2'));
      expect(service.events[1].kind, equals('stt'));
      expect(service.events[2].source, equals('remote_api'));
      expect(service.events[2].kind, equals('ocr'));
      expect(service.events[2].cachedTokens, equals(150));
      expect(service.events[2].outputTokens, equals(60));
    });
  });
}
