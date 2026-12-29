import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:food_tracker/core/models/github_release_model.dart';

/// Progress callback for binary APK downloads.
/// [ratio] is between 0.0 and 1.0 (or 0.0 if total length is unknown).
typedef UpdateDownloadProgressCallback = void Function(
  double ratio,
  int receivedBytes,
  int totalBytes,
);

/// Interface contract for querying GitHub Releases and downloading app updates.
abstract interface class IAppUpdateService {
  /// Fetches the latest published release metadata from GitHub Releases API.
  /// Returns `null` if the repository has no releases or if network is offline.
  Future<GitHubReleaseModel?> checkLatestRelease();

  /// Fetches published releases from GitHub Releases API with local TTL caching.
  Future<List<GitHubReleaseModel>> fetchReleases({
    int perPage = 15,
    bool forceRefresh = false,
  });

  /// Compares semantic versions, returning `true` if [latestTag] is newer than [currentVersion].
  /// Cleans leading 'v'/'V' and metadata suffixes like '+1'.
  bool isUpdateAvailable(String currentVersion, String latestTag);

  /// Returns the device's ordered list of supported Android ABIs (e.g. `['arm64-v8a', 'armeabi-v7a']`).
  /// Returns an empty list on non-Android platforms or if the platform channel fails.
  Future<List<String>> getSupportedAbis();

  /// Downloads the APK from [downloadUrl] by streaming into the application's
  /// cache updates directory (`cache/updates/update_vX.Y.Z_<abi>.apk` when [assetKey] is set).
  /// When [expectedSha256] is non-empty, deletes the file and throws on checksum mismatch.
  /// Reports real-time download progression via [onProgress].
  Future<File> downloadApk({
    required String downloadUrl,
    required String versionTag,
    UpdateDownloadProgressCallback? onProgress,
    http.Client? client,
    Directory? destinationDirectory,
    String? expectedSha256,
    String? assetKey,
  });
}
