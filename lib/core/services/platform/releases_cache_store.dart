import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show immutable;
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/github_release_model.dart';

/// Snapshot of cached GitHub releases, save timestamp, and optional HTTP ETag.
@immutable
class CachedReleases {
  final List<GitHubReleaseModel> releases;
  final DateTime? cachedAt;
  final String? etag;

  const CachedReleases({
    this.releases = const [],
    this.cachedAt,
    this.etag,
  });

  bool get isEmpty => releases.isEmpty;
  bool get isNotEmpty => releases.isNotEmpty;
}

/// Local cache store for GitHub Releases with TTL checks and HTTP ETag metadata.
/// Stores payloads in a local cache file when [cacheDirectoryProvider] is supplied,
/// keeping `SharedPreferences` lightweight for metadata-only or legacy callers.
class ReleasesCacheStore {
  static const String cacheKey = 'github_releases_cache_v1';
  static const String cacheTimestampKey = 'github_releases_cache_ts_v1';
  static const String cacheEtagKey = 'github_releases_cache_etag_v1';
  static const String cacheFileName = 'github_releases_cache_v1.json';
  static const Duration cacheTtl = Duration(minutes: 15);

  final Future<SharedPreferences> Function() _prefsProvider;
  final Future<Directory> Function()? _cacheDirectoryProvider;

  ReleasesCacheStore({
    Future<SharedPreferences> Function()? prefsProvider,
    Future<Directory> Function()? cacheDirectoryProvider,
  })  : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
        _cacheDirectoryProvider = cacheDirectoryProvider;

  bool isFresh(DateTime? cachedAt, {DateTime? now}) {
    if (cachedAt == null) return false;
    final age = (now ?? DateTime.now()).difference(cachedAt);
    return !age.isNegative && age < cacheTtl;
  }

  Future<File?> _resolveCacheFile() async {
    final provider = _cacheDirectoryProvider;
    if (provider == null) return null;
    try {
      final dir = await provider();
      if (!await dir.exists()) await dir.create(recursive: true);
      return File(path.join(dir.path, cacheFileName));
    } catch (_) {
      return null;
    }
  }

  Future<CachedReleases> read() async {
    try {
      final prefs = await _prefsProvider();
      String? rawJson;
      final file = await _resolveCacheFile();
      if (file != null && await file.exists()) {
        rawJson = await file.readAsString();
      }
      rawJson ??= prefs.getString(cacheKey);
      if (rawJson == null || rawJson.isEmpty) {
        return CachedReleases(etag: prefs.getString(cacheEtagKey));
      }
      final dynamic decoded = json.decode(rawJson);
      if (decoded is! List) {
        return CachedReleases(etag: prefs.getString(cacheEtagKey));
      }
      final items = <GitHubReleaseModel>[];
      for (final entry in decoded) {
        if (entry is Map<String, dynamic>) {
          items.add(GitHubReleaseModel.fromCacheJson(entry));
        }
      }
      final ts = prefs.getInt(cacheTimestampKey);
      final cachedAt = ts != null ? DateTime.fromMillisecondsSinceEpoch(ts) : null;
      return CachedReleases(
        releases: List.unmodifiable(items),
        cachedAt: cachedAt,
        etag: prefs.getString(cacheEtagKey),
      );
    } catch (_) {
      return const CachedReleases();
    }
  }

  Future<void> write(
    List<GitHubReleaseModel> releases, {
    String? etag,
    DateTime? now,
  }) async {
    try {
      final prefs = await _prefsProvider();
      final encoded = json.encode(
        releases.map((r) => r.toJson()).toList(growable: false),
      );
      final file = await _resolveCacheFile();
      if (file != null) {
        await file.writeAsString(encoded, flush: true);
        await prefs.remove(cacheKey);
      } else {
        await prefs.setString(cacheKey, encoded);
      }
      await prefs.setInt(
        cacheTimestampKey,
        (now ?? DateTime.now()).millisecondsSinceEpoch,
      );
      if (etag != null && etag.trim().isNotEmpty) {
        await prefs.setString(cacheEtagKey, etag.trim());
      }
    } catch (_) {
      // Cache persistence is best-effort and must never break network flows.
    }
  }

  /// Refreshes only the timestamp (e.g. after HTTP 304 Not Modified).
  Future<void> touchTimestamp({String? etag, DateTime? now}) async {
    try {
      final prefs = await _prefsProvider();
      await prefs.setInt(
        cacheTimestampKey,
        (now ?? DateTime.now()).millisecondsSinceEpoch,
      );
      if (etag != null && etag.trim().isNotEmpty) {
        await prefs.setString(cacheEtagKey, etag.trim());
      }
    } catch (_) {}
  }
}
