import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/core/services/platform/app_update_service.dart';
import 'package:food_tracker/core/services/platform/app_installer_service.dart';
import 'package:food_tracker/core/services/platform/releases_cache_store.dart';

/// Lightweight mock HTTP client for deterministic unit testing.
class MockHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request) handler;

  MockHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);
}

void main() {
  group('GitHubReleaseModel Tests', () {
    test('parses official GitHub release JSON with APK asset', () {
      final jsonPayload = {
        'tag_name': 'v1.3.0', 'name': 'v1.3.0 - Auto-Actualizador In-App',
        'body': '## Novedades\n- Sistema de actualización automática.',
        'html_url': 'https://github.com/VICTOREB13/App-Food-Tracker/releases/tag/v1.3.0',
        'published_at': '2026-10-06T12:00:00Z',
        'assets': [
          {'name': 'source.zip', 'browser_download_url': 'https://example.com/source.zip', 'size': 1024},
          {'name': 'app-release.apk', 'browser_download_url': 'https://github.com/releases/download/v1.3.0/app-release.apk', 'size': 25600000},
        ],
      };
      final release = GitHubReleaseModel.fromJson(jsonPayload);

      expect(release.tagName, equals('v1.3.0'));
      expect(release.title, equals('v1.3.0 - Auto-Actualizador In-App'));
      expect(release.releaseNotes, contains('Sistema de actualización automática'));
      expect(release.htmlUrl, equals('https://github.com/VICTOREB13/App-Food-Tracker/releases/tag/v1.3.0'));
      expect(release.publishedAt.year, equals(2026));
      expect(release.hasApk, isTrue);
      expect(release.apkDownloadUrl, equals('https://github.com/releases/download/v1.3.0/app-release.apk'));
      expect(release.apkSizeBytes, equals(25600000));
    });

    test('parses release without APK assets gracefully', () {
      final jsonPayload = {
        'tag_name': 'v1.2.0', 'name': '', 'body': 'Sin APK adjunto',
        'html_url': 'https://github.com/releases/v1.2.0',
        'published_at': '2026-09-01T00:00:00Z', 'assets': <Map<String, dynamic>>[],
      };
      final release = GitHubReleaseModel.fromJson(jsonPayload);
      expect(release.tagName, equals('v1.2.0'));
      expect(release.title, equals('v1.2.0'));
      expect(release.hasApk, isFalse);
      expect(release.apkDownloadUrl, isNull);
      expect(release.apkSizeBytes, isNull);
    });

    test('prefers universal APK over split-ABI APKs when all assets are present', () {
      final release = GitHubReleaseModel.fromJson(const {
        'tag_name': 'v1.9.0',
        'name': 'v1.9.0',
        'body': 'Split ABI test',
        'html_url': 'https://github.com/releases/v1.9.0',
        'published_at': '2026-12-27T12:00:00Z',
        'assets': [
          {'name': 'Victor-Engineer-Food-Tracker-Android-arm64-v8a.apk', 'browser_download_url': 'https://example.com/arm64.apk', 'size': 30000000},
          {'name': 'Victor-Engineer-Food-Tracker-Android-armeabi-v7a.apk', 'browser_download_url': 'https://example.com/armv7.apk', 'size': 28000000},
          {'name': 'Victor-Engineer-Food-Tracker-Android-x86_64.apk', 'browser_download_url': 'https://example.com/x86_64.apk', 'size': 32000000},
          {'name': 'Victor-Engineer-Food-Tracker-Android.apk', 'browser_download_url': 'https://example.com/universal.apk', 'size': 82000000},
        ],
      });
      expect(release.apkDownloadUrl, equals('https://example.com/universal.apk'));
      expect(release.apkSizeBytes, equals(82000000));
    });

    test('serializes to JSON cleanly', () {
      final model = GitHubReleaseModel(
        tagName: 'v1.3.0', title: 'Release 1.3.0', releaseNotes: 'Notas',
        apkDownloadUrl: 'https://apk.url', apkSizeBytes: 5000,
        publishedAt: DateTime(2026, 10, 6), htmlUrl: 'https://release.url',
      );
      final map = model.toJson();
      expect(map['tag_name'], equals('v1.3.0'));
      expect(map['apk_download_url'], equals('https://apk.url'));
      expect(map['apk_size_bytes'], equals(5000));
    });
  });

  group('AppUpdateService SemVer Comparison Tests', () {
    late AppUpdateService service;
    setUp(() => service = AppUpdateService());

    test('detects newer minor/major/patch version', () {
      expect(service.isUpdateAvailable('1.2.5', 'v1.3.0'), isTrue);
      expect(service.isUpdateAvailable('1.9.9', 'v2.0.0'), isTrue);
      expect(service.isUpdateAvailable('1.2.5', '1.2.6'), isTrue);
    });

    test('returns false when latest tag matches or is older than current version', () {
      expect(service.isUpdateAvailable('1.2.5', '1.2.5'), isFalse);
      expect(service.isUpdateAvailable('1.2.5', 'v1.2.5'), isFalse);
      expect(service.isUpdateAvailable('v1.2.5', '1.2.5'), isFalse);
      expect(service.isUpdateAvailable('1.2.5', 'v1.2.4'), isFalse);
      expect(service.isUpdateAvailable('2.0.0', 'v1.9.9'), isFalse);
    });

    test('handles build suffixes, revisions, and empty strings', () {
      expect(service.isUpdateAvailable('1.2.5+1', 'v1.3.0+2'), isTrue);
      expect(service.isUpdateAvailable('1.2.5+2', 'v1.2.5+1'), isFalse);
      expect(service.isUpdateAvailable('1.2.5', '1.2.5.1'), isTrue);
      expect(service.isUpdateAvailable('1.2.5.2', '1.2.5.1'), isFalse);
      expect(service.isUpdateAvailable('', 'v1.0.0'), isTrue);
      expect(service.isUpdateAvailable('1.0.0', ''), isFalse);
    });
  });

  group('AppUpdateService checkLatestRelease Network Tests', () {
    test('successfully fetches and parses latest release on HTTP 200', () async {
      final mockClient = MockHttpClient((request) async {
        expect(request.url.path, endsWith('/releases/latest'));
        expect(request.headers['Accept'], equals('application/vnd.github.v3+json'));
        expect(request.headers['User-Agent'], equals('VictorEngineer-FoodTracker'));

        final body = json.encode({
          'tag_name': 'v1.3.0', 'name': 'v1.3.0 - Update', 'body': 'Changelog',
          'html_url': 'https://github.com/release/1.3.0', 'published_at': '2026-10-06T10:00:00Z',
          'assets': [{'name': 'food-tracker.apk', 'browser_download_url': 'https://download.apk', 'size': 12345678}],
        });

        return http.StreamedResponse(
          Stream.value(utf8.encode(body)), 200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = AppUpdateService(client: mockClient);
      final release = await service.checkLatestRelease();

      expect(release, isNotNull);
      expect(release!.tagName, equals('v1.3.0'));
      expect(release.apkDownloadUrl, equals('https://download.apk'));
    });

    test('returns null when GitHub returns 404 (no releases published)', () async {
      final mockClient = MockHttpClient((request) async {
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 404);
      });

      final service = AppUpdateService(client: mockClient);
      final release = await service.checkLatestRelease();

      expect(release, isNull);
    });

    test('throws HttpException on server errors (e.g. HTTP 500)', () async {
      final mockClient = MockHttpClient((request) async {
        return http.StreamedResponse(Stream.value(utf8.encode('Server Error')), 500);
      });

      final service = AppUpdateService(client: mockClient);

      expect(() => service.checkLatestRelease(), throwsA(isA<HttpException>()));
    });
  });

  group('AppUpdateService downloadApk Streaming Tests', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('app_update_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('streams binary APK chunks and reports progression via onProgress', () async {
      final testData = List.generate(1000, (i) => i % 256);
      final totalSize = testData.length;
      final mockClient = MockHttpClient((request) async {
        expect(request.url.toString(), equals('https://github.com/download/app.apk'));
        final stream = Stream.fromIterable([
          testData.sublist(0, 250), testData.sublist(250, 500),
          testData.sublist(500, 750), testData.sublist(750, 1000),
        ]);
        return http.StreamedResponse(stream, 200, contentLength: totalSize);
      });

      final progressRatios = <double>[];
      final receivedBytesList = <int>[];
      final service = AppUpdateService(client: mockClient, baseDirectoryProvider: () async => tempDir);
      final file = await service.downloadApk(
        downloadUrl: 'https://github.com/download/app.apk',
        versionTag: 'v1.3.0',
        destinationDirectory: tempDir,
        onProgress: (ratio, received, total) {
          progressRatios.add(ratio);
          receivedBytesList.add(received);
          expect(total, equals(totalSize));
        },
      );

      expect(await file.exists(), isTrue);
      expect(await file.length(), equals(totalSize));
      expect(file.path, endsWith('update_v1.3.0.apk'));
      expect(progressRatios, isNotEmpty);
      expect(progressRatios.last, equals(1.0));
      expect(receivedBytesList.last, equals(totalSize));
    });

    test('throws HttpException if APK download responds with HTTP error code', () async {
      final mockClient = MockHttpClient((request) async => http.StreamedResponse(Stream.value([]), 403));
      final service = AppUpdateService(client: mockClient);
      expect(
        () => service.downloadApk(
          downloadUrl: 'https://github.com/download/forbidden.apk',
          versionTag: 'v1.3.0',
          destinationDirectory: tempDir,
        ),
        throwsA(isA<HttpException>()),
      );
    });

    test('resumes interrupted download sending Range header and appending on HTTP 206', () async {
      final partFile = File(path.join(tempDir.path, 'update_v1.3.0.apk.part'));
      final initialBytes = List.generate(500, (i) => i % 256);
      await partFile.writeAsBytes(initialBytes);
      final remainingBytes = List.generate(500, (i) => (i + 500) % 256);
      const totalSize = 1000;

      final mockClient = MockHttpClient((request) async {
        expect(request.headers['Range'], equals('bytes=500-'));
        return http.StreamedResponse(
          Stream.value(remainingBytes),
          206,
          contentLength: 500,
          headers: {'content-range': 'bytes 500-999/1000'},
        );
      });

      final service = AppUpdateService(client: mockClient, baseDirectoryProvider: () async => tempDir);
      final file = await service.downloadApk(
        downloadUrl: 'https://github.com/download/app.apk',
        versionTag: 'v1.3.0',
        destinationDirectory: tempDir,
      );

      expect(await file.exists(), isTrue);
      expect(await file.length(), equals(totalSize));
      expect(await partFile.exists(), isFalse);
    });

    test('recovers from HTTP 416 Range Not Satisfiable by deleting .part and restarting from 0', () async {
      final partFile = File(path.join(tempDir.path, 'update_v1.3.0.apk.part'));
      await partFile.writeAsBytes(List.generate(2000, (i) => 1));
      int requestCount = 0;
      final fullBytes = List.generate(1000, (i) => i % 256);

      final mockClient = MockHttpClient((request) async {
        requestCount++;
        if (requestCount == 1) {
          expect(request.headers['Range'], equals('bytes=2000-'));
          return http.StreamedResponse(Stream.value([]), 416);
        }
        expect(request.headers.containsKey('Range'), isFalse);
        return http.StreamedResponse(Stream.value(fullBytes), 200, contentLength: 1000);
      });

      final service = AppUpdateService(client: mockClient, baseDirectoryProvider: () async => tempDir);
      final file = await service.downloadApk(
        downloadUrl: 'https://github.com/download/app.apk',
        versionTag: 'v1.3.0',
        destinationDirectory: tempDir,
      );

      expect(requestCount, equals(2));
      expect(await file.exists(), isTrue);
      expect(await file.length(), equals(1000));
      expect(await partFile.exists(), isFalse);
    });

    test('overwrites existing .part file from byte 0 when server ignores Range and responds 200', () async {
      final partFile = File(path.join(tempDir.path, 'update_v1.3.0.apk.part'));
      await partFile.writeAsBytes(List.generate(300, (i) => 99));
      final fullBytes = List.generate(1000, (i) => i % 256);
      final mockClient = MockHttpClient((request) async =>
          http.StreamedResponse(Stream.value(fullBytes), 200, contentLength: 1000));

      final service = AppUpdateService(client: mockClient, baseDirectoryProvider: () async => tempDir);
      final file = await service.downloadApk(
        downloadUrl: 'https://github.com/download/app.apk',
        versionTag: 'v1.3.0',
        destinationDirectory: tempDir,
      );

      expect(await file.exists(), isTrue);
      expect(await file.length(), equals(1000));
      expect(await partFile.exists(), isFalse);
    });
  });

  group('AppInstallerService Web Release Fallback Tests', () {
    test('openWebRelease gracefully rejects invalid URIs', () async {
      final installer = AppInstallerService();
      final result = await installer.openWebRelease(':::invalid-uri:::');
      expect(result, isFalse);
    });
  });

  group('GitHubReleaseModel Cache & Prerelease Tests', () {
    test('parses prerelease flag and round-trips through fromCacheJson', () {
      final release = GitHubReleaseModel.fromJson(const {
        'tag_name': 'v1.7.0-beta.1',
        'name': 'Beta 1',
        'body': '### Added\n- Timeline',
        'html_url': 'https://github.com/releases/v1.7.0-beta.1',
        'published_at': '2026-12-22T10:00:00Z',
        'prerelease': true,
        'assets': [
          {
            'name': 'app.apk',
            'browser_download_url': 'https://github.com/app.apk',
            'size': 2048,
          },
        ],
      });

      final restored = GitHubReleaseModel.fromCacheJson(release.toJson());
      expect(restored.tagName, equals('v1.7.0-beta.1'));
      expect(restored.title, equals('Beta 1'));
      expect(restored.isPrerelease, isTrue);
      expect(restored.apkDownloadUrl, equals('https://github.com/app.apk'));
      expect(restored.apkSizeBytes, equals(2048));
      expect(restored.publishedAt.year, equals(2026));
    });

    test('fromCacheJson falls back publishedAt to epoch on invalid date', () {
      final restored = GitHubReleaseModel.fromCacheJson(const {
        'tag_name': 'v1.0.0',
        'published_at': 'not-a-date',
      });
      expect(restored.publishedAt, equals(DateTime.fromMillisecondsSinceEpoch(0)));
      expect(restored.isPrerelease, isFalse);
      expect(restored.title, equals('v1.0.0'));
    });
  });

  group('AppUpdateService fetchReleases Cache & Network Tests', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    String sampleReleasesJson() => json.encode([
          {
            'tag_name': 'v1.7.0',
            'name': 'Release 1.7.0',
            'body': '### Added\n- Timeline',
            'html_url': 'https://github.com/release/1.7.0',
            'published_at': '2026-12-22T12:00:00Z',
            'prerelease': false,
            'assets': [
              {
                'name': 'app.apk',
                'browser_download_url': 'https://github.com/app.apk',
                'size': 40000000,
              },
            ],
          },
        ]);

    test('fetches releases on HTTP 200 and writes local cache', () async {
      final mockClient = MockHttpClient((request) async {
        expect(request.url.path, endsWith('/releases'));
        expect(request.url.queryParameters['per_page'], equals('10'));
        return http.StreamedResponse(
          Stream.value(utf8.encode(sampleReleasesJson())),
          200,
        );
      });

      final service = AppUpdateService(client: mockClient);
      final releases = await service.fetchReleases(perPage: 10);
      final prefs = await SharedPreferences.getInstance();

      expect(releases.length, equals(1));
      expect(releases.single.tagName, equals('v1.7.0'));
      expect(prefs.getString(ReleasesCacheStore.cacheKey), isNotEmpty);
      expect(prefs.getInt(ReleasesCacheStore.cacheTimestampKey), isNotNull);
    });

    test('returns fresh cached releases without hitting HTTP', () async {
      final cachedModel = GitHubReleaseModel(
        tagName: 'v1.6.0',
        title: 'Cached 1.6.0',
        releaseNotes: '### Added\n- Cached note',
        publishedAt: DateTime(2026, 12, 20),
        htmlUrl: 'https://github.com/release/1.6.0',
      );
      SharedPreferences.setMockInitialValues({
        ReleasesCacheStore.cacheKey: json.encode([cachedModel.toJson()]),
        ReleasesCacheStore.cacheTimestampKey: DateTime.now().millisecondsSinceEpoch,
      });

      var calls = 0;
      final mockClient = MockHttpClient((_) async {
        calls++;
        return http.StreamedResponse(Stream.value(utf8.encode('[]')), 200);
      });

      final service = AppUpdateService(client: mockClient);
      final releases = await service.fetchReleases();

      expect(calls, equals(0));
      expect(releases.single.tagName, equals('v1.6.0'));
    });

    test('forceRefresh bypasses fresh cache and calls HTTP', () async {
      final cachedModel = GitHubReleaseModel(
        tagName: 'v1.6.0',
        title: 'Cached',
        releaseNotes: '',
        publishedAt: DateTime(2026, 12, 20),
        htmlUrl: 'https://github.com/release/1.6.0',
      );
      SharedPreferences.setMockInitialValues({
        ReleasesCacheStore.cacheKey: json.encode([cachedModel.toJson()]),
        ReleasesCacheStore.cacheTimestampKey: DateTime.now().millisecondsSinceEpoch,
      });

      var calls = 0;
      final mockClient = MockHttpClient((_) async {
        calls++;
        return http.StreamedResponse(
          Stream.value(utf8.encode(sampleReleasesJson())),
          200,
        );
      });

      final service = AppUpdateService(client: mockClient);
      final releases = await service.fetchReleases(forceRefresh: true);

      expect(calls, equals(1));
      expect(releases.single.tagName, equals('v1.7.0'));
    });

    test('falls back to stale cache when network fails', () async {
      final cachedModel = GitHubReleaseModel(
        tagName: 'v1.6.0',
        title: 'Stale',
        releaseNotes: 'Notas guardadas',
        publishedAt: DateTime(2026, 12, 1),
        htmlUrl: 'https://github.com/release/1.6.0',
      );
      SharedPreferences.setMockInitialValues({
        ReleasesCacheStore.cacheKey: json.encode([cachedModel.toJson()]),
        ReleasesCacheStore.cacheTimestampKey:
            DateTime.now().subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
      });

      final mockClient = MockHttpClient((_) async {
        throw const SocketException('Offline');
      });

      final service = AppUpdateService(client: mockClient);
      final releases = await service.fetchReleases();

      expect(releases.single.tagName, equals('v1.6.0'));
    });

    test('returns empty list on HTTP 404 and rethrows HTTP 500 with empty cache', () async {
      final notFoundClient = MockHttpClient(
        (_) async => http.StreamedResponse(Stream.value(utf8.encode('{}')), 404),
      );
      expect(await AppUpdateService(client: notFoundClient).fetchReleases(), isEmpty);

      final errorClient = MockHttpClient(
        (_) async => http.StreamedResponse(Stream.value(utf8.encode('err')), 500),
      );
      expect(
        () => AppUpdateService(client: errorClient).fetchReleases(),
        throwsA(isA<HttpException>()),
      );
    });
  });
}
