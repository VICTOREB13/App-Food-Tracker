import 'package:flutter/foundation.dart';

/// Immutable model representing a release published on GitHub Releases.
@immutable
class GitHubReleaseModel {
  /// The Git tag name associated with the release (e.g. 'v1.3.0').
  final String tagName;

  /// The display title of the release.
  final String title;

  /// Markdown release notes and changelog describing changes.
  final String releaseNotes;

  /// Direct browser download URL for the standalone APK asset, if available.
  final String? apkDownloadUrl;

  /// Size of the APK binary in bytes, if available.
  final int? apkSizeBytes;

  /// Optional lowercase SHA-256 hex digest reported by GitHub Releases asset metadata.
  final String? apkSha256;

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
    this.apkSizeBytes,
    this.apkSha256,
    required this.publishedAt,
    required this.htmlUrl,
    this.isPrerelease = false,
  });

  /// Factory parser for GitHub Releases REST API payload.
  factory GitHubReleaseModel.fromJson(Map<String, dynamic> json) {
    final rawTag = (json['tag_name'] as String?)?.trim() ?? '';
    final rawTitle = (json['name'] as String?)?.trim();
    final title = (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : (rawTag.isNotEmpty ? rawTag : 'Release');
    final releaseNotes = (json['body'] as String?) ?? '';
    final htmlUrl = (json['html_url'] as String?) ?? '';
    final isPrerelease = json['prerelease'] as bool? ?? false;
    final publishedAtStr = json['published_at'] as String?;
    final publishedAt = (publishedAtStr != null)
        ? (DateTime.tryParse(publishedAtStr) ?? DateTime.now())
        : DateTime.now();

    String? apkUrl;
    int? apkSize;
    String? apkDigest;
    String? fallbackApkUrl;
    int? fallbackApkSize;
    String? fallbackApkDigest;

    String? parseDigest(Object? raw) {
      final s = raw?.toString().trim().toLowerCase() ?? '';
      if (s.isEmpty) return null;
      return s.startsWith('sha256:') ? s.substring(7).trim() : s;
    }

    final assets = json['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is Map<String, dynamic>) {
          final assetName = (asset['name'] as String?)?.toLowerCase() ?? '';
          if (!assetName.endsWith('.apk')) continue;
          final url = asset['browser_download_url'] as String?;
          final size = asset['size'] as int?;
          final digest = parseDigest(asset['digest']);
          final isSplitAbi = assetName.contains('arm64-v8a') ||
              assetName.contains('armeabi-v7a') ||
              assetName.contains('x86_64') ||
              assetName.contains('split');
          if (!isSplitAbi) {
            apkUrl = url;
            apkSize = size;
            apkDigest = digest;
            break;
          }
          fallbackApkUrl ??= url;
          fallbackApkSize ??= size;
          fallbackApkDigest ??= digest;
        }
      }
    }
    apkUrl ??= fallbackApkUrl;
    apkSize ??= fallbackApkSize;
    apkDigest ??= fallbackApkDigest;

    return GitHubReleaseModel(
      tagName: rawTag,
      title: title,
      releaseNotes: releaseNotes,
      apkDownloadUrl: apkUrl,
      apkSizeBytes: apkSize,
      apkSha256: apkDigest,
      publishedAt: publishedAt,
      htmlUrl: htmlUrl,
      isPrerelease: isPrerelease,
    );
  }

  /// Factory parser for flat local cache JSON produced by [toJson].
  factory GitHubReleaseModel.fromCacheJson(Map<String, dynamic> json) {
    final rawTag = (json['tag_name'] as String?)?.trim() ?? '';
    final rawTitle = (json['title'] as String?)?.trim();
    final title = (rawTitle != null && rawTitle.isNotEmpty)
        ? rawTitle
        : (rawTag.isNotEmpty ? rawTag : 'Release');
    final publishedAtStr = json['published_at'] as String?;
    final publishedAt = publishedAtStr != null
        ? (DateTime.tryParse(publishedAtStr) ??
            DateTime.fromMillisecondsSinceEpoch(0))
        : DateTime.fromMillisecondsSinceEpoch(0);
    final rawSize = json['apk_size_bytes'];
    final apkSize =
        rawSize is int ? rawSize : (rawSize is num ? rawSize.toInt() : null);

    return GitHubReleaseModel(
      tagName: rawTag,
      title: title,
      releaseNotes: (json['release_notes'] as String?) ?? '',
      apkDownloadUrl: json['apk_download_url'] as String?,
      apkSizeBytes: apkSize,
      apkSha256: json['apk_sha256'] as String?,
      publishedAt: publishedAt,
      htmlUrl: (json['html_url'] as String?) ?? '',
      isPrerelease: json['is_prerelease'] as bool? ?? false,
    );
  }

  /// Whether an APK asset is available for in-app download and installation.
  bool get hasApk => apkDownloadUrl != null && apkDownloadUrl!.isNotEmpty;

  /// Converts the model to a JSON map.
  Map<String, dynamic> toJson() => {
    'tag_name': tagName,
    'title': title,
    'release_notes': releaseNotes,
    'apk_download_url': apkDownloadUrl,
    'apk_size_bytes': apkSizeBytes,
    if (apkSha256 != null) 'apk_sha256': apkSha256,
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
