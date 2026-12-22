import 'dart:convert';
import 'package:flutter/foundation.dart' show immutable;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/github_release_model.dart';

/// Snapshot of cached GitHub releases and their save timestamp.
@immutable
class CachedReleases {
  final List<GitHubReleaseModel> releases;
  final DateTime? cachedAt;

  const CachedReleases({
    this.releases = const [],
    this.cachedAt,
  });

  bool get isEmpty => releases.isEmpty;
  bool get isNotEmpty => releases.isNotEmpty;
}

/// Local SharedPreferences cache store for GitHub Releases with TTL checks.
class ReleasesCacheStore {
  static const String cacheKey = 'github_releases_cache_v1';
  static const String cacheTimestampKey = 'github_releases_cache_ts_v1';
  static const Duration cacheTtl = Duration(minutes: 15);

  final Future<SharedPreferences> Function() _prefsProvider;

  ReleasesCacheStore({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  bool isFresh(DateTime? cachedAt, {DateTime? now}) {
    if (cachedAt == null) return false;
    final age = (now ?? DateTime.now()).difference(cachedAt);
    return !age.isNegative && age < cacheTtl;
  }

  Future<CachedReleases> read() async {
    try {
      final prefs = await _prefsProvider();
      final rawJson = prefs.getString(cacheKey);
      if (rawJson == null || rawJson.isEmpty) {
        return const CachedReleases();
      }
      final dynamic decoded = json.decode(rawJson);
      if (decoded is! List) {
        return const CachedReleases();
      }
      final items = <GitHubReleaseModel>[];
      for (final entry in decoded) {
        if (entry is Map<String, dynamic>) {
          items.add(GitHubReleaseModel.fromCacheJson(entry));
        }
      }
      final ts = prefs.getInt(cacheTimestampKey);
      final cachedAt =
          ts != null ? DateTime.fromMillisecondsSinceEpoch(ts) : null;
      return CachedReleases(
        releases: List.unmodifiable(items),
        cachedAt: cachedAt,
      );
    } catch (_) {
      return const CachedReleases();
    }
  }

  Future<void> write(List<GitHubReleaseModel> releases, {DateTime? now}) async {
    try {
      final prefs = await _prefsProvider();
      final encoded = json.encode(
        releases.map((r) => r.toJson()).toList(growable: false),
      );
      await prefs.setString(cacheKey, encoded);
      await prefs.setInt(
        cacheTimestampKey,
        (now ?? DateTime.now()).millisecondsSinceEpoch,
      );
    } catch (_) {
      // Cache persistence is best-effort and must never break network flows.
    }
  }
}
