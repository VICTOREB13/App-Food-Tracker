import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'app_installer_service.dart';
import 'app_update_security_helper.dart';
import 'releases_cache_store.dart';

/// Service responsible for checking GitHub Releases for updates (with ETag / 304)
/// and streaming SHA-256 verified APK downloads to the local cache directory.
class AppUpdateService implements IAppUpdateService {
  static AppUpdateService? _instance;
  static AppUpdateService get instance => _instance ??= AppUpdateService();

  final http.Client _client;
  final bool _ownsClient;
  final String _repository;
  final Future<Directory> Function()? _baseDirectoryProvider;
  final ReleasesCacheStore _cacheStore;
  final Future<SharedPreferences> Function() _prefsProvider;
  final Duration _latestReleaseTimeout;
  final Duration _downloadChunkTimeout;
  final MethodChannel _installerChannel;

  static const String defaultRepository = 'VICTOREB13/App-Food-Tracker';
  static const String defaultUserAgent = 'VictorEngineer-FoodTracker';
  static const Duration _requestTimeout = Duration(seconds: 12);
  static const Duration _latestReleaseCacheTtl = Duration(hours: 24);
  static const String _latestReleaseCacheKey = 'latest_release_cache_json';
  static const String _latestReleaseCacheTsKey = 'latest_release_cache_ts';
  static const String _latestReleaseEtagKey = 'latest_release_cache_etag';
  static final RegExp _leadingDigits = RegExp(r'^\d+');

  AppUpdateService({
    http.Client? client,
    String repository = defaultRepository,
    Future<Directory> Function()? baseDirectoryProvider,
    Future<SharedPreferences> Function()? prefsProvider,
    Duration latestReleaseTimeout = const Duration(seconds: 10),
    Duration downloadChunkTimeout = const Duration(seconds: 30),
    MethodChannel? installerChannel,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _repository = repository,
        _baseDirectoryProvider = baseDirectoryProvider,
        _cacheStore = ReleasesCacheStore(
          prefsProvider: prefsProvider,
          cacheDirectoryProvider: baseDirectoryProvider,
        ),
        _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
        _latestReleaseTimeout = latestReleaseTimeout,
        _downloadChunkTimeout = downloadChunkTimeout,
        _installerChannel = installerChannel ?? const MethodChannel(AppInstallerService.channelName);

  /// Closes the underlying HTTP client if owned by this service instance.
  void dispose() {
    if (_ownsClient) _client.close();
  }

  Map<String, String> _githubHeaders({String? etag}) => {
        'Accept': 'application/vnd.github.v3+json',
        'User-Agent': defaultUserAgent,
        if (etag != null && etag.trim().isNotEmpty) 'If-None-Match': etag.trim(),
      };

  @override
  Future<GitHubReleaseModel?> checkLatestRelease({bool forceRefresh = false}) async {
    final cachedEntry = await _readCachedLatestRelease(ignoreTtl: true);
    if (!forceRefresh && cachedEntry.release != null && cachedEntry.isFresh) {
      return cachedEntry.release;
    }

    final uri = Uri.parse('https://api.github.com/repos/$_repository/releases/latest');
    final response = await _client
        .get(uri, headers: _githubHeaders(etag: forceRefresh ? null : cachedEntry.etag))
        .timeout(_latestReleaseTimeout);

    if (response.statusCode == 304 && cachedEntry.release != null) {
      await _touchLatestReleaseTimestamp(etag: response.headers['etag']);
      return cachedEntry.release;
    }
    if (response.statusCode == 200) {
      final dynamic decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        final release = GitHubReleaseModel.fromJson(decoded);
        await _writeCachedLatestRelease(release, etag: response.headers['etag']);
        return release;
      }
      return null;
    }
    if (response.statusCode == 404) return null;
    throw HttpException(
      'Error al consultar actualizaciones en GitHub (HTTP ${response.statusCode})',
      uri: uri,
    );
  }

  Future<({GitHubReleaseModel? release, String? etag, bool isFresh})>
      _readCachedLatestRelease({bool ignoreTtl = false}) async {
    try {
      final prefs = await _prefsProvider();
      final etag = prefs.getString(_latestReleaseEtagKey);
      final rawTs = prefs.getInt(_latestReleaseCacheTsKey);
      final rawJson = prefs.getString(_latestReleaseCacheKey);
      if (rawJson == null || rawJson.isEmpty) {
        return (release: null, etag: etag, isFresh: false);
      }
      final dynamic decoded = json.decode(rawJson);
      final release = decoded is Map<String, dynamic>
          ? GitHubReleaseModel.fromCacheJson(decoded)
          : null;
      if (release == null) return (release: null, etag: etag, isFresh: false);
      final isFresh = rawTs != null &&
          !DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(rawTs)).isNegative &&
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(rawTs)) < _latestReleaseCacheTtl;
      if (!ignoreTtl && !isFresh) return (release: null, etag: etag, isFresh: false);
      return (release: release, etag: etag, isFresh: isFresh);
    } catch (_) {
      return (release: null, etag: null, isFresh: false);
    }
  }

  Future<void> _writeCachedLatestRelease(GitHubReleaseModel release, {String? etag}) =>
      _persistLatestCache(releaseJson: json.encode(release.toJson()), etag: etag);

  Future<void> _touchLatestReleaseTimestamp({String? etag}) => _persistLatestCache(etag: etag);

  Future<void> _persistLatestCache({String? releaseJson, String? etag}) async {
    try {
      final prefs = await _prefsProvider();
      if (releaseJson != null) await prefs.setString(_latestReleaseCacheKey, releaseJson);
      await prefs.setInt(_latestReleaseCacheTsKey, DateTime.now().millisecondsSinceEpoch);
      if (etag != null && etag.trim().isNotEmpty) await prefs.setString(_latestReleaseEtagKey, etag.trim());
    } catch (_) {}
  }

  @override
  Future<List<GitHubReleaseModel>> fetchReleases({
    int perPage = 15,
    bool forceRefresh = false,
  }) async {
    final cached = await _cacheStore.read();
    if (!forceRefresh && cached.isNotEmpty && _cacheStore.isFresh(cached.cachedAt)) {
      return cached.releases;
    }
    final uri = Uri.parse('https://api.github.com/repos/$_repository/releases?per_page=$perPage');
    try {
      final response = await _client
          .get(uri, headers: _githubHeaders(etag: forceRefresh ? null : cached.etag))
          .timeout(_requestTimeout);
      if (response.statusCode == 304 && cached.isNotEmpty) {
        await _cacheStore.touchTimestamp(etag: response.headers['etag']);
        return cached.releases;
      }
      if (response.statusCode == 200) {
        final dynamic decoded = json.decode(response.body);
        if (decoded is! List) return cached.releases;
        final releases = decoded.whereType<Map<String, dynamic>>().map(GitHubReleaseModel.fromJson).toList();
        await _cacheStore.write(releases, etag: response.headers['etag']);
        return List.unmodifiable(releases);
      }
      if (response.statusCode == 404) return const [];
      throw HttpException('Error al obtener historial de versiones (HTTP ${response.statusCode})', uri: uri);
    } catch (_) {
      if (cached.isNotEmpty) return cached.releases;
      rethrow;
    }
  }

  @override
  bool isUpdateAvailable(String currentVersion, String latestTag) {
    final currentSemVer = _parseSemVer(currentVersion);
    final latestSemVer = _parseSemVer(latestTag);
    final length = currentSemVer.length > latestSemVer.length ? currentSemVer.length : latestSemVer.length;
    for (int i = 0; i < length; i++) {
      final currentPart = i < currentSemVer.length ? currentSemVer[i] : 0;
      final latestPart = i < latestSemVer.length ? latestSemVer[i] : 0;
      if (latestPart > currentPart) return true;
      if (latestPart < currentPart) return false;
    }
    return false;
  }

  @override
  Future<List<String>> getSupportedAbis() async {
    if (!Platform.isAndroid) return const <String>[];
    try {
      final raw = await _installerChannel.invokeListMethod<String>('getSupportedAbis');
      if (raw == null || raw.isEmpty) return const <String>[];
      return List.unmodifiable(raw.map((e) => e.trim()).where((e) => e.isNotEmpty));
    } catch (_) {
      return const <String>[];
    }
  }

  @override
  Future<File> downloadApk({
    required String downloadUrl,
    required String versionTag,
    UpdateDownloadProgressCallback? onProgress,
    http.Client? client,
    Directory? destinationDirectory,
    String? expectedSha256,
    String? assetKey,
  }) async {
    final activeClient = client ?? _client;
    final cacheDir = destinationDirectory ?? await _getUpdatesDirectory();
    final fileName = AppUpdateSecurityHelper.buildApkFileName(versionTag, assetKey: assetKey);
    final targetFile = File(path.join(cacheDir.path, fileName));
    final partFile = File(path.join(cacheDir.path, '$fileName.part'));

    int existingBytes = await partFile.exists() ? await partFile.length() : 0;
    final requestUri = Uri.parse(downloadUrl);
    var request = http.Request('GET', requestUri)..headers['User-Agent'] = defaultUserAgent;
    if (existingBytes > 0) request.headers['Range'] = 'bytes=$existingBytes-';

    var streamedResponse = await activeClient.send(request);
    if (streamedResponse.statusCode == 416) {
      if (await partFile.exists()) await partFile.delete();
      existingBytes = 0;
      request = http.Request('GET', requestUri)..headers['User-Agent'] = defaultUserAgent;
      streamedResponse = await activeClient.send(request);
    }
    if (streamedResponse.statusCode < 200 || streamedResponse.statusCode >= 300) {
      throw HttpException('Fallo al descargar el archivo APK (HTTP ${streamedResponse.statusCode})', uri: requestUri);
    }

    final isPartial = streamedResponse.statusCode == 206;
    int receivedBytes = isPartial ? existingBytes : 0;
    int totalBytes = streamedResponse.contentLength ?? 0;
    if (isPartial) {
      final contentRange = streamedResponse.headers['content-range'];
      final slashIndex = contentRange?.lastIndexOf('/') ?? -1;
      totalBytes = (slashIndex != -1 && contentRange != null)
          ? (int.tryParse(contentRange.substring(slashIndex + 1).trim()) ?? 0)
          : 0;
      if (totalBytes == 0 && streamedResponse.contentLength != null) {
        totalBytes = existingBytes + streamedResponse.contentLength!;
      }
    }

    final sink = partFile.openWrite(mode: isPartial ? FileMode.append : FileMode.write);
    try {
      await for (final chunk in streamedResponse.stream.timeout(_downloadChunkTimeout)) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (onProgress != null) {
          final ratio = totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
          onProgress(ratio, receivedBytes, totalBytes);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (await targetFile.exists()) await targetFile.delete();
    await partFile.rename(targetFile.path);
    await AppUpdateSecurityHelper.verifyApkIntegrity(targetFile, expectedSha256);
    await AppUpdateSecurityHelper.pruneOldApks(cacheDir, keepFileName: fileName);
    return targetFile;
  }

  Future<Directory> _getUpdatesDirectory() async {
    final baseDir = _baseDirectoryProvider != null ? await _baseDirectoryProvider() : await getTemporaryDirectory();
    final updatesDir = Directory(path.join(baseDir.path, 'updates'));
    if (!await updatesDir.exists()) await updatesDir.create(recursive: true);
    return updatesDir;
  }

  List<int> _parseSemVer(String raw) {
    var text = raw.trim();
    if (text.startsWith('v') || text.startsWith('V')) text = text.substring(1).trim();
    final plusIndex = text.indexOf('+');
    if (plusIndex != -1) text = text.substring(0, plusIndex).trim();
    final dashIndex = text.indexOf('-');
    if (dashIndex != -1) text = text.substring(0, dashIndex).trim();
    if (text.isEmpty) return [0, 0, 0];
    final numbers = text.split('.').map((part) => int.tryParse(part) ?? int.parse(_leadingDigits.firstMatch(part)?.group(0) ?? '0')).toList();
    while (numbers.length < 3) {
      numbers.add(0);
    }
    return numbers;
  }
}
