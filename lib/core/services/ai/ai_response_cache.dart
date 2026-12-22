import 'dart:collection';
import 'dart:typed_data';
import 'package:food_tracker/core/services/ai/sha256_util.dart';

class _CacheEntry {
  final Object? value;
  final DateTime expiresAt;

  const _CacheEntry(this.value, this.expiresAt);
}

/// Bounded O(1) LRU in-memory response cache with TTL and SHA-256 content keys.
/// Never stores raw image or audio bytes—only content hashes.
class AiResponseCache {
  static const int defaultMaxEntries = 32;
  static const Duration defaultMealTtl = Duration(minutes: 30);
  static const Duration dietAdvisorTtl = Duration(minutes: 60);

  static final AiResponseCache instance = AiResponseCache();

  final int maxEntries;
  final Duration defaultTtl;
  final DateTime Function() _clock;
  final LinkedHashMap<String, _CacheEntry> _entries = LinkedHashMap<String, _CacheEntry>();

  AiResponseCache({
    this.maxEntries = defaultMaxEntries,
    this.defaultTtl = defaultMealTtl,
    DateTime Function()? clock,
  })  : assert(maxEntries > 0),
        _clock = clock ?? DateTime.now;

  int get length => _entries.length;

  /// Builds a deterministic, collision-resistant SHA-256 cache key for meal analysis.
  static String buildMealKey({
    required String operation,
    required String model,
    required String language,
    String? thinkingLevel,
    String? masterPrompt,
    String? pantryContext,
    String? userContext,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    List<Uint8List>? mediaPayloads,
    String? extraKey,
  }) {
    final op = _norm(operation).toLowerCase();
    final normModel = _norm(model).replaceFirst(RegExp(r'^models/'), '').toLowerCase();
    final parts = <String>[
      op,
      normModel,
      _norm(language).toLowerCase(),
      _norm(thinkingLevel).toUpperCase(),
      _norm(masterPrompt),
      _norm(pantryContext),
      _norm(userContext),
      dishwareDiameterCm != null ? dishwareDiameterCm.toStringAsFixed(2) : '',
      dishDepthCm != null ? dishDepthCm.toStringAsFixed(2) : '',
      _norm(dishShape).toLowerCase(),
      _norm(extraKey),
    ];

    if (mediaPayloads != null && mediaPayloads.isNotEmpty) {
      for (final bytes in mediaPayloads) {
        parts.add(sha256Hex(bytes));
      }
    }

    final canonical = parts.map((p) => '${p.length}:$p').join('|');
    return '$op:${sha256String(canonical)}';
  }

  static String _norm(String? raw) => (raw ?? '').replaceAll('\r\n', '\n').trim();

  /// Returns a cached value of type [T] if present and unexpired, refreshing LRU order.
  T? get<T>(String key) {
    final entry = _entries[key];
    if (entry == null) return null;

    if (_clock().isAfter(entry.expiresAt)) {
      _entries.remove(key);
      return null;
    }

    final value = entry.value;
    if (value is! T) return null;

    _entries.remove(key);
    _entries[key] = entry;
    return value;
  }

  /// Stores [value] under [key], evicting least-recently-used entries past [maxEntries].
  void put<T>(String key, T value, {Duration? ttl}) {
    final effectiveTtl = ttl ?? defaultTtl;
    if (effectiveTtl <= Duration.zero) {
      _entries.remove(key);
      return;
    }

    _entries.remove(key);
    _entries[key] = _CacheEntry(value, _clock().add(effectiveTtl));

    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  /// Removes all entries whose keys start with [prefix].
  void invalidatePrefix(String prefix) {
    _entries.removeWhere((key, _) => key.startsWith(prefix));
  }

  /// Removes all cached entries.
  void clear() {
    _entries.clear();
  }
}
