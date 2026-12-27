import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'releases_cache_store.dart';

/// Service responsible for checking GitHub Releases for updates and
/// streaming binary APK downloads to the local cache directory.
class AppUpdateService implements IAppUpdateService {
  static AppUpdateService? _instance;
  static AppUpdateService get instance => _instance ??= AppUpdateService();

  final http.Client _client;
  final String _repository;
  final Future<Directory> Function()? _baseDirectoryProvider;
  final ReleasesCacheStore _cacheStore;
  final Future<SharedPreferences> Function() _prefsProvider;
  final Duration _latestReleaseTimeout;
  final Duration _downloadChunkTimeout;

  static const String defaultRepository = 'VICTOREB13/App-Food-Tracker';
  static const String defaultUserAgent = 'VictorEngineer-FoodTracker';
  static const Duration _requestTimeout = Duration(seconds: 12);
  static const Duration _latestReleaseCacheTtl = Duration(hours: 24);
  static const String _latestReleaseCacheKey = 'latest_release_cache_json';
  static const String _latestReleaseCacheTsKey = 'latest_release_cache_ts';

  AppUpdateService({
    http.Client? client,
    String repository = defaultRepository,
    Future<Directory> Function()? baseDirectoryProvider,
    Future<SharedPreferences> Function()? prefsProvider,
    Duration latestReleaseTimeout = const Duration(seconds: 10),
    Duration downloadChunkTimeout = const Duration(seconds: 30),
  })  : _client = client ?? http.Client(),
        _repository = repository,
        _baseDirectoryProvider = baseDirectoryProvider,
        _cacheStore = ReleasesCacheStore(prefsProvider: prefsProvider),
        _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
        _latestReleaseTimeout = latestReleaseTimeout,
        _downloadChunkTimeout = downloadChunkTimeout;

  Map<String, String> get _githubHeaders => const {
        'Accept': 'application/vnd.github.v3+json',
        'User-Agent': defaultUserAgent,
      };

  @override
  Future<GitHubReleaseModel?> checkLatestRelease({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = await _readCachedLatestRelease();
      if (cached != null) return cached;
    }

    final uri = Uri.parse('https://api.github.com/repos/$_repository/releases/latest');
    final response = await _client.get(uri, headers: _githubHeaders).timeout(_latestReleaseTimeout);

    if (response.statusCode == 200) {
      final dynamic decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        final release = GitHubReleaseModel.fromJson(decoded);
        await _writeCachedLatestRelease(release);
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

  Future<GitHubReleaseModel?> _readCachedLatestRelease() async {
    try {
      final prefs = await _prefsProvider();
      final rawTs = prefs.getInt(_latestReleaseCacheTsKey);
      final rawJson = prefs.getString(_latestReleaseCacheKey);
      if (rawTs == null || rawJson == null || rawJson.isEmpty) return null;
      final age = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(rawTs));
      if (age.isNegative || age >= _latestReleaseCacheTtl) return null;
      final dynamic decoded = json.decode(rawJson);
      return decoded is Map<String, dynamic> ? GitHubReleaseModel.fromCacheJson(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCachedLatestRelease(GitHubReleaseModel release) async {
    try {
      final prefs = await _prefsProvider();
      await prefs.setString(_latestReleaseCacheKey, json.encode(release.toJson()));
      await prefs.setInt(_latestReleaseCacheTsKey, DateTime.now().millisecondsSinceEpoch);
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
      final response = await _client.get(uri, headers: _githubHeaders).timeout(_requestTimeout);
      if (response.statusCode == 200) {
        final dynamic decoded = json.decode(response.body);
        if (decoded is! List) return cached.releases;
        final releases = decoded.whereType<Map<String, dynamic>>().map(GitHubReleaseModel.fromJson).toList();
        await _cacheStore.write(releases);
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
  Future<File> downloadApk({
    required String downloadUrl,
    required String versionTag,
    UpdateDownloadProgressCallback? onProgress,
    http.Client? client,
    Directory? destinationDirectory,
  }) async {
    final activeClient = client ?? _client;
    final cacheDir = destinationDirectory ?? await _getUpdatesDirectory();
    final sanitizedTag = versionTag.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final fileName = 'update_v$sanitizedTag.apk';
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
    int totalBytes = 0;
    if (isPartial) {
      final contentRange = streamedResponse.headers['content-range'];
      final slashIndex = contentRange?.lastIndexOf('/') ?? -1;
      if (slashIndex != -1 && contentRange != null) {
        totalBytes = int.tryParse(contentRange.substring(slashIndex + 1).trim()) ?? 0;
      }
      if (totalBytes == 0 && streamedResponse.contentLength != null) {
        totalBytes = existingBytes + streamedResponse.contentLength!;
      }
    } else {
      totalBytes = streamedResponse.contentLength ?? 0;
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
    final numbers = text.split('.').map((part) {
      final parsed = int.tryParse(part);
      if (parsed != null) return parsed;
      final numericMatch = RegExp(r'^\d+').firstMatch(part);
      return numericMatch != null ? int.parse(numericMatch.group(0)!) : 0;
    }).toList();
    while (numbers.length < 3) {
      numbers.add(0);
    }
    return numbers;
  }
}
