import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Immutable, sanitized telemetry event stored in [LocalTelemetryService].
@immutable
class TelemetryEvent {
  final String kind;
  final String source;
  final int latencyMs;
  final String? model;
  final int cachedTokens;
  final int outputTokens;
  final String? fallbackReason;
  final DateTime timestamp;

  const TelemetryEvent({
    required this.kind, required this.source, required this.latencyMs,
    this.model, this.cachedTokens = 0, this.outputTokens = 0,
    this.fallbackReason, required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'kind': kind, 'source': source, 'latency_ms': latencyMs,
        if (model != null) 'model': model,
        'cached_tokens': cachedTokens, 'output_tokens': outputTokens,
        if (fallbackReason != null) 'fallback_reason': fallbackReason,
        'timestamp': timestamp.toUtc().toIso8601String(),
      };

  static TelemetryEvent? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final parsedTs = DateTime.tryParse('${raw['timestamp'] ?? ''}')?.toUtc();
    return TelemetryEvent(
      kind: LocalTelemetryService.sanitizeKind('${raw['kind'] ?? ''}'),
      source: LocalTelemetryService.sanitizeSource('${raw['source'] ?? ''}'),
      latencyMs: LocalTelemetryService.sanitizeCount(raw['latency_ms']),
      model: LocalTelemetryService.sanitizeModel(raw['model']?.toString()),
      cachedTokens: LocalTelemetryService.sanitizeCount(raw['cached_tokens']),
      outputTokens: LocalTelemetryService.sanitizeCount(raw['output_tokens']),
      fallbackReason: LocalTelemetryService.sanitizeReason(raw['fallback_reason']?.toString()),
      timestamp: parsedTs ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

/// Aggregated metrics computed over the current ring-buffer window.
@immutable
class TelemetrySummary {
  final int totalEvents, cacheHits, localOfflineHits, remoteCalls, errors;
  final double hitRatePercent, avgLatencyMs;

  const TelemetrySummary({
    required this.totalEvents, required this.cacheHits,
    required this.localOfflineHits, required this.remoteCalls,
    required this.errors, required this.hitRatePercent,
    required this.avgLatencyMs,
  });

  Map<String, dynamic> toMap() => {
        'total_events': totalEvents, 'cache_hits': cacheHits,
        'local_offline_hits': localOfflineHits, 'remote_calls': remoteCalls,
        'errors': errors,
        'hit_rate_percent': double.parse(hitRatePercent.toStringAsFixed(1)),
        'avg_latency_ms': double.parse(avgLatencyMs.toStringAsFixed(1)),
      };
}

/// Bounded local-only ring-buffer for sanitized AI and database telemetry.
class LocalTelemetryService {
  static const int maxCapacity = 250;
  static const int maxModelLength = 64;
  static const int maxReasonLength = 80;
  static const String fileName = 'telemetry_ring_buffer.json';
  static const Set<String> allowedKinds = {'vision', 'gate', 'ocr', 'stt', 'barcode', 'search', 'db'};
  static const Set<String> allowedSources = {'cache_hit_l1', 'cache_hit_l2', 'dhash_reuse', 'local_offline', 'remote_api', 'error'};
  static const Set<String> _cacheHitSources = {'cache_hit_l1', 'cache_hit_l2', 'dhash_reuse'};

  static final RegExp _bearerRe = RegExp(r'Bearer\s+\S+', caseSensitive: false);
  static final RegExp _googleKeyRe = RegExp(r'AIza[A-Za-z0-9_\-]+');
  static final RegExp _openaiKeyRe = RegExp(r'\bsk-[A-Za-z0-9_\-]{4,}');
  static final RegExp _kvSecretRe = RegExp(r'(?:api[_-]?key|key|token|access_token|secret|password|auth|prompt|system_instruction)\s*[:=]\s*[^\s&;,]+', caseSensitive: false);
  static final RegExp _emailRe = RegExp(r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}');
  static final RegExp _fileUriRe = RegExp(r'file://\S+', caseSensitive: false);
  static final RegExp _urlRe = RegExp(r'https?://\S+', caseSensitive: false);
  static final RegExp _winPathRe = RegExp(r'[A-Za-z]:[\\/][^\s,;]*');
  static final RegExp _unixPathRe = RegExp(r'(?<!\w)(?:/[A-Za-z0-9._\-]+){2,}');
  static final RegExp _controlRe = RegExp(r'[\x00-\x1F\x7F]+');
  static final RegExp _whitespaceRe = RegExp(r'\s+');

  static LocalTelemetryService? _mockInstance;
  static final LocalTelemetryService _instance = LocalTelemetryService();
  static LocalTelemetryService get instance => _mockInstance ?? _instance;

  @visibleForTesting
  static void setMockInstance(LocalTelemetryService? mock) => _mockInstance = mock;
  @visibleForTesting
  static void resetInstance() {
    _mockInstance?.disposeForTesting();
    _mockInstance = null;
  }

  final int capacity;
  final Directory Function()? _directoryProvider;
  final Duration persistDebounce;
  final Queue<TelemetryEvent> _events = Queue<TelemetryEvent>();
  Timer? _persistTimer;
  Future<void>? _activeWrite;
  bool _dirty = false;

  LocalTelemetryService({
    this.capacity = maxCapacity,
    Directory Function()? directoryProvider,
    this.persistDebounce = const Duration(milliseconds: 500),
  })  : assert(capacity > 0),
        _directoryProvider = directoryProvider;

  List<TelemetryEvent> get events => List<TelemetryEvent>.unmodifiable(_events);

  static String kindForOperation(String operation) {
    final op = operation.trim().toLowerCase();
    if (allowedKinds.contains(op)) return op;
    if (op.contains('speech') || op.contains('stt') || op.contains('voice')) return 'stt';
    if (op.contains('ocr') || op.contains('label')) return 'ocr';
    if (op.contains('gate')) return 'gate';
    if (op.contains('barcode')) return 'barcode';
    if (op.contains('search')) return 'search';
    if (op.contains('db') || op.contains('sqlite')) return 'db';
    return 'vision';
  }

  static String sanitizeKind(String raw) => allowedKinds.contains(raw.trim().toLowerCase()) ? raw.trim().toLowerCase() : 'vision';
  static String sanitizeSource(String raw) => allowedSources.contains(raw.trim().toLowerCase()) ? raw.trim().toLowerCase() : 'error';

  static int sanitizeCount(dynamic raw) {
    final parsed = raw is num ? raw : num.tryParse(raw?.toString() ?? '');
    return (parsed == null || !parsed.isFinite || parsed < 0) ? 0 : parsed.round();
  }

  static String? _sanitizeText(String? raw, int maxLen) {
    if (raw == null) return null;
    final clean = raw
        .replaceAll(_controlRe, ' ')
        .replaceAll(_bearerRe, 'Bearer [REDACTED]')
        .replaceAll(_googleKeyRe, '[REDACTED]')
        .replaceAll(_openaiKeyRe, '[REDACTED]')
        .replaceAll(_kvSecretRe, '[REDACTED]')
        .replaceAll(_emailRe, '[EMAIL]')
        .replaceAll(_fileUriRe, '[PATH]')
        .replaceAll(_urlRe, '[URL]')
        .replaceAll(_winPathRe, '[PATH]')
        .replaceAll(_unixPathRe, '[PATH]')
        .replaceAll(_whitespaceRe, ' ')
        .trim();
    if (clean.isEmpty) return null;
    return clean.length > maxLen ? clean.substring(0, maxLen) : clean;
  }

  static String? sanitizeModel(String? raw) => _sanitizeText(raw, maxModelLength);
  static String? sanitizeReason(String? raw) => _sanitizeText(raw, maxReasonLength);

  void record({
    required String kind, required String source, int latencyMs = 0,
    String? model, int cachedTokens = 0, int outputTokens = 0,
    String? fallbackReason, DateTime? timestamp,
  }) {
    _events.addLast(TelemetryEvent(
      kind: sanitizeKind(kind), source: sanitizeSource(source),
      latencyMs: sanitizeCount(latencyMs), model: sanitizeModel(model),
      cachedTokens: sanitizeCount(cachedTokens), outputTokens: sanitizeCount(outputTokens),
      fallbackReason: sanitizeReason(fallbackReason),
      timestamp: (timestamp ?? DateTime.now()).toUtc(),
    ));
    while (_events.length > capacity) {
      _events.removeFirst();
    }
    _schedulePersist();
  }

  TelemetrySummary summarize() {
    final total = _events.length;
    if (total == 0) {
      return const TelemetrySummary(totalEvents: 0, cacheHits: 0, localOfflineHits: 0, remoteCalls: 0, errors: 0, hitRatePercent: 0, avgLatencyMs: 0);
    }
    var cacheHits = 0, offline = 0, remote = 0, errors = 0, totalLatency = 0;
    for (final e in _events) {
      totalLatency += e.latencyMs;
      if (_cacheHitSources.contains(e.source)) {
        cacheHits++;
      } else if (e.source == 'local_offline') {
        offline++;
      } else if (e.source == 'remote_api') {
        remote++;
      } else {
        errors++;
      }
    }
    return TelemetrySummary(
      totalEvents: total, cacheHits: cacheHits, localOfflineHits: offline,
      remoteCalls: remote, errors: errors,
      hitRatePercent: (cacheHits * 100.0) / total,
      avgLatencyMs: totalLatency / total,
    );
  }

  String exportSanitizedJson() => const JsonEncoder.withIndent('  ').convert({
        'schema_version': 1, 'capacity': capacity,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'summary': summarize().toMap(),
        'events': _events.map((e) => e.toJson()).toList(growable: false),
      });

  Future<void> load() async {
    try {
      final file = await _resolveFile();
      if (file == null || !await file.exists()) return;
      final decoded = json.decode(await file.readAsString());
      if (decoded is! Map || decoded['events'] is! List) return;
      _events.clear();
      for (final raw in decoded['events'] as List<dynamic>) {
        final ev = TelemetryEvent.fromJson(raw);
        if (ev != null) _events.addLast(ev);
      }
      while (_events.length > capacity) {
        _events.removeFirst();
      }
    } catch (_) {}
  }

  Future<void> clear() async {
    disposeForTesting();
    _events.clear();
    await _writeSnapshot();
  }

  Future<void> flush() async {
    _persistTimer?.cancel();
    _persistTimer = null;
    if (_dirty) {
      _dirty = false;
      await _writeSnapshot();
    } else if (_activeWrite != null) {
      await _activeWrite;
    }
  }

  void _schedulePersist() {
    _dirty = true;
    _persistTimer?.cancel();
    _persistTimer = Timer(persistDebounce, () {
      _persistTimer = null;
      if (!_dirty) return;
      _dirty = false;
      unawaited(_writeSnapshot());
    });
  }

  Future<File?> _resolveFile() async {
    try {
      final dir = _directoryProvider != null ? _directoryProvider() : await getApplicationSupportDirectory();
      if (!await dir.exists()) await dir.create(recursive: true);
      return File(p.join(dir.path, fileName));
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeSnapshot() {
    final prev = _activeWrite ?? Future<void>.value();
    final next = prev.catchError((_) {}).then((_) async {
      try {
        final file = await _resolveFile();
        if (file != null) await file.writeAsString(exportSanitizedJson(), flush: false);
      } catch (_) {}
    });
    _activeWrite = next;
    return next;
  }

  @visibleForTesting
  void disposeForTesting() {
    _persistTimer?.cancel();
    _persistTimer = null;
    _dirty = false;
  }
}
