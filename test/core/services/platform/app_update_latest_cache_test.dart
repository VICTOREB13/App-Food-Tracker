import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/core/services/platform/app_update_service.dart';

class _StubHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request) handler;
  _StubHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);
}

void main() {
  group('AppUpdateService latest release 24h cache & timeouts', () {
    const cacheKey = 'latest_release_cache_json';
    const cacheTsKey = 'latest_release_cache_ts';

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    String sampleLatestJson(String tag) => json.encode({
          'tag_name': tag,
          'name': 'Release $tag',
          'body': 'Notas',
          'html_url': 'https://github.com/release/$tag',
          'published_at': '2026-12-27T10:00:00Z',
          'assets': [
            {
              'name': 'app.apk',
              'browser_download_url': 'https://github.com/$tag.apk',
              'size': 1024,
            },
          ],
        });

    test('returns cached latest release within 24h without hitting HTTP', () async {
      final cached = GitHubReleaseModel(
        tagName: 'v1.8.2',
        title: 'Cached 1.8.2',
        releaseNotes: 'Notas',
        publishedAt: DateTime(2026, 12, 27),
        htmlUrl: 'https://github.com/release/v1.8.2',
      );
      SharedPreferences.setMockInitialValues({
        cacheKey: json.encode(cached.toJson()),
        cacheTsKey: DateTime.now().subtract(const Duration(hours: 23)).millisecondsSinceEpoch,
      });

      var calls = 0;
      final client = _StubHttpClient((_) async {
        calls++;
        return http.StreamedResponse(Stream.value(utf8.encode(sampleLatestJson('v1.9.0'))), 200);
      });

      final service = AppUpdateService(client: client);
      final result = await service.checkLatestRelease();

      expect(calls, equals(0));
      expect(result?.tagName, equals('v1.8.2'));
    });

    test('refreshes cache after 24h expiry or when forceRefresh is true', () async {
      final stale = GitHubReleaseModel(
        tagName: 'v1.8.1',
        title: 'Stale',
        releaseNotes: '',
        publishedAt: DateTime(2026, 12, 20),
        htmlUrl: 'https://github.com/release/v1.8.1',
      );
      SharedPreferences.setMockInitialValues({
        cacheKey: json.encode(stale.toJson()),
        cacheTsKey: DateTime.now().subtract(const Duration(hours: 25)).millisecondsSinceEpoch,
      });

      var calls = 0;
      final client = _StubHttpClient((_) async {
        calls++;
        return http.StreamedResponse(
          Stream.value(utf8.encode(sampleLatestJson('v1.9.0'))),
          200,
        );
      });

      final service = AppUpdateService(client: client);
      final refreshed = await service.checkLatestRelease();
      expect(calls, equals(1));
      expect(refreshed?.tagName, equals('v1.9.0'));

      final forced = await service.checkLatestRelease(forceRefresh: true);
      expect(calls, equals(2));
      expect(forced?.tagName, equals('v1.9.0'));
    });

    test('times out stalled checkLatestRelease request cleanly', () async {
      final never = Completer<http.StreamedResponse>();
      final client = _StubHttpClient((_) => never.future);
      final service = AppUpdateService(
        client: client,
        latestReleaseTimeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        () => service.checkLatestRelease(forceRefresh: true),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('times out stalled downloadApk stream chunk cleanly', () async {
      final tempDir = await Directory.systemTemp.createTemp('apk_timeout_test_');
      final controller = StreamController<List<int>>();
      addTearDown(() async {
        await controller.close();
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final client = _StubHttpClient((_) async {
        return http.StreamedResponse(controller.stream, 200, contentLength: 100);
      });
      final service = AppUpdateService(
        client: client,
        downloadChunkTimeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        () => service.downloadApk(
          downloadUrl: 'https://github.com/stalled.apk',
          versionTag: 'v1.9.0',
          destinationDirectory: tempDir,
        ),
        throwsA(isA<TimeoutException>()),
      );
    });
  });
}
