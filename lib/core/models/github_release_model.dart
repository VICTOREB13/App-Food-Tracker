import 'package:flutter/foundation.dart';
import 'apk_asset_model.dart';

export 'apk_asset_model.dart';

/// Immutable model representing a release published on GitHub Releases.
@immutable
class GitHubReleaseModel {
  static final RegExp _bodyChecksumRow = RegExp(
    r'`([^`\n]+\.apk)`[^`\n]*\|[^`\n]*\|[^`\n]*`([a-fA-F0-9]{64})`',
    caseSensitive: false,
  );
  static final RegExp _bodyChecksumPair = RegExp(
    r'`([^`\n]+\.apk)`[^\n]{0,120}`([a-fA-F0-9]{64})`',
    caseSensitive: false,
  );

  /// The Git tag name associated with the release (e.g. 'v1.3.0').
  final String tagName;

  /// The display title of the release.
  final String title;

  /// Markdown release notes and changelog describing changes.
  final String releaseNotes;

  /// Direct browser download URL for the primary/universal APK asset, if available.
  final String? apkDownloadUrl;

  /// Filename of the primary/universal APK asset, if available.
  final String? apkName;

  /// Size of the primary/universal APK binary in bytes, if available.
  final int? apkSizeBytes;

  /// Optional lowercase SHA-256 hex digest for the primary/universal APK asset.
  final String? apkSha256;

  /// Parsed APK assets keyed by `'universal'`, `'arm64-v8a'`, `'armeabi-v7a'`, or `'x86_64'`.
  final Map<String, ApkAsset> apkAssets;

  /// Timestamp when the release was published on GitHub.
  final DateTime publishedAt;

  /// Web URL pointing to the release page on GitHub.
  final String htmlUrl;

  /// Whether this release is marked as a prerelease (alpha/beta/rc) on GitHub.
  final bool isPrerelease;

  const GitHubReleaseModel({
    required this.tagName,
    required this.title,
    required this.releaseNotes,
    this.apkDownloadUrl,
    this.apkName,
    this.apkSizeBytes,
    this.apkSha256,
    this.apkAssets = const {},
    required this.publishedAt,
    required this.htmlUrl,
    this.isPrerelease = false,
  });

  /// Normalizes a raw digest string (e.g. `sha256:abc...`) into lowercase 64-char hex.
  static String? parseDigest(Object? raw) => ApkAsset.parseDigest(raw);

  static String? _classifyAbiKey(String lowerAssetName) {
    if (lowerAssetName.contains('arm64-v8a')) return 'arm64-v8a';
    if (lowerAssetName.contains('armeabi-v7a')) return 'armeabi-v7a';
    if (lowerAssetName.contains('x86_64')) return 'x86_64';
    if (lowerAssetName.contains('split')) return null;
    return 'universal';
  }

  static Map<String, String> _parseBodyChecksums(String body) {
    final checksums = <String, String>{};
    for (final pattern in [_bodyChecksumRow, _bodyChecksumPair]) {
      for (final match in pattern.allMatches(body)) {
        final name = match.group(1)?.trim().toLowerCase();
        final digest = match.group(2)?.trim().toLowerCase();
        if (name != null && digest != null) checksums.putIfAbsent(name, () => digest);
      }
    }
    return checksums;
  }

  /// Factory parser for GitHub Releases REST API payload.
  factory GitHubReleaseModel.fromJson(Map<String, dynamic> json) {
    final rawTag = (json['tag_name'] as String?)?.trim() ?? '';
    final rawTitle = (json['name'] as String?)?.trim();
    final title = (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : (rawTag.isNotEmpty ? rawTag : 'Release');
    final releaseNotes = (json['body'] as String?) ?? '';
    final publishedAtStr = json['published_at'] as String?;
    final publishedAt = (publishedAtStr != null) ? (DateTime.tryParse(publishedAtStr) ?? DateTime.now()) : DateTime.now();

    final bodyChecksums = _parseBodyChecksums(releaseNotes);
    final parsedAssets = <String, ApkAsset>{};
    ApkAsset? unknownSplitFallback;

    final assets = json['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is! Map<String, dynamic>) continue;
        final rawName = (asset['name'] as String?)?.trim() ?? '';
        final lowerName = rawName.toLowerCase();
        if (!lowerName.endsWith('.apk')) continue;
        final url = (asset['browser_download_url'] as String?)?.trim() ?? '';
        if (url.isEmpty) continue;
        final rawSize = asset['size'];
        final size = rawSize is int ? rawSize : (rawSize is num ? rawSize.toInt() : null);
        final digest = parseDigest(asset['digest']) ?? bodyChecksums[lowerName];
        final abiKey = _classifyAbiKey(lowerName);
        if (abiKey == null) {
          unknownSplitFallback ??= ApkAsset(abiKey: 'universal', name: rawName, downloadUrl: url, sizeBytes: size, sha256: digest);
          continue;
        }
        parsedAssets.putIfAbsent(
          abiKey,
          () => ApkAsset(abiKey: abiKey, name: rawName, downloadUrl: url, sizeBytes: size, sha256: digest),
        );
      }
    }

    final primary = parsedAssets['universal'] ?? parsedAssets.values.firstOrNull ?? unknownSplitFallback;
    return GitHubReleaseModel(
      tagName: rawTag,
      title: title,
      releaseNotes: releaseNotes,
      apkDownloadUrl: primary?.downloadUrl,
      apkName: primary?.name,
      apkSizeBytes: primary?.sizeBytes,
      apkSha256: primary?.sha256,
      apkAssets: Map.unmodifiable(parsedAssets),
      publishedAt: publishedAt,
      htmlUrl: (json['html_url'] as String?) ?? '',
      isPrerelease: json['prerelease'] as bool? ?? false,
    );
  }

  /// Factory parser for flat local cache JSON produced by [toJson].
  factory GitHubReleaseModel.fromCacheJson(Map<String, dynamic> json) {
    final rawTag = (json['tag_name'] as String?)?.trim() ?? '';
    final rawTitle = (json['title'] as String?)?.trim();
    final title = (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : (rawTag.isNotEmpty ? rawTag : 'Release');
    final publishedAtStr = json['published_at'] as String?;
    final publishedAt = publishedAtStr != null
        ? (DateTime.tryParse(publishedAtStr) ?? DateTime.fromMillisecondsSinceEpoch(0))
        : DateTime.fromMillisecondsSinceEpoch(0);
    final rawSize = json['apk_size_bytes'];
    final apkSize = rawSize is int ? rawSize : (rawSize is num ? rawSize.toInt() : null);

    final parsedAssets = <String, ApkAsset>{};
    final rawAssets = json['apk_assets'];
    if (rawAssets is Map) {
      for (final entry in rawAssets.entries) {
        final key = entry.key.toString().trim().toLowerCase();
        final value = entry.value;
        if (value is Map<String, dynamic>) {
          final parsed = ApkAsset.fromJson(value, fallbackAbiKey: key);
          if (parsed.downloadUrl.isNotEmpty) parsedAssets[key] = parsed;
        }
      }
    }

    return GitHubReleaseModel(
      tagName: rawTag,
      title: title,
      releaseNotes: (json['release_notes'] as String?) ?? '',
      apkDownloadUrl: json['apk_download_url'] as String?,
      apkName: json['apk_name'] as String?,
      apkSizeBytes: apkSize,
      apkSha256: parseDigest(json['apk_sha256']),
      apkAssets: Map.unmodifiable(parsedAssets),
      publishedAt: publishedAt,
      htmlUrl: (json['html_url'] as String?) ?? '',
      isPrerelease: json['is_prerelease'] as bool? ?? false,
    );
  }

  /// Selects the best APK asset for [supportedAbis] in priority order,
  /// falling back safely to `'universal'` and then legacy [apkDownloadUrl].
  ApkAsset? selectAssetForAbis(List<String> supportedAbis) {
    for (final rawAbi in supportedAbis) {
      final abi = rawAbi.trim().toLowerCase();
      if (abi.isEmpty) continue;
      final match = apkAssets[abi];
      if (match != null && match.downloadUrl.isNotEmpty) return match;
    }
    final universal = apkAssets['universal'];
    if (universal != null && universal.downloadUrl.isNotEmpty) return universal;
    final legacyUrl = apkDownloadUrl?.trim() ?? '';
    if (apkAssets.isEmpty && legacyUrl.isNotEmpty) {
      return ApkAsset(abiKey: 'universal', name: apkName ?? '', downloadUrl: legacyUrl, sizeBytes: apkSizeBytes, sha256: apkSha256);
    }
    return null;
  }

  /// Whether an APK asset is available for in-app download and installation.
  bool get hasApk => (apkDownloadUrl != null && apkDownloadUrl!.isNotEmpty) || apkAssets.isNotEmpty;

  /// Converts the model to a JSON map.
  Map<String, dynamic> toJson() => {
        'tag_name': tagName,
        'title': title,
        'release_notes': releaseNotes,
        'apk_download_url': apkDownloadUrl,
        if (apkName != null) 'apk_name': apkName,
        'apk_size_bytes': apkSizeBytes,
        if (apkSha256 != null) 'apk_sha256': apkSha256,
        if (apkAssets.isNotEmpty) 'apk_assets': {for (final e in apkAssets.entries) e.key: e.value.toJson()},
        'published_at': publishedAt.toIso8601String(),
        'html_url': htmlUrl,
        'is_prerelease': isPrerelease,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GitHubReleaseModel &&
          runtimeType == other.runtimeType &&
          tagName == other.tagName &&
          apkDownloadUrl == other.apkDownloadUrl;

  @override
  int get hashCode => tagName.hashCode ^ apkDownloadUrl.hashCode;

  @override
  String toString() => 'GitHubReleaseModel(tag: $tagName, title: $title, hasApk: $hasApk)';
}
