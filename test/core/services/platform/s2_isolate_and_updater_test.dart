import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/core/services/export/clinical_excel_export_service.dart';
import 'package:food_tracker/core/services/export/clinical_pdf_export_service.dart';
import 'package:food_tracker/core/services/platform/app_update_security_helper.dart';
import 'package:food_tracker/core/services/platform/app_update_service.dart';
import 'package:food_tracker/core/services/platform/changelog_parser.dart';
import 'package:food_tracker/core/services/platform/releases_cache_store.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';

class _StubHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  _StubHttpClient(this.handler);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);
}

void main() {
  group('S2 Isolate Exports, ChangelogParser & Hardened Updater', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    test('generateClinicalPdf and parseAsync execute cleanly via Isolate.run', () async {
      final meal = Meal(
        id: 'iso-1',
        name: 'Salmón al horno',
        date: DateTime(2026, 12, 10, 14, 0),
        calories: 420,
        protein: 38,
        carbs: 6,
        fat: 26,
      );
      final pdfBytes = await ClinicalPdfExportService.instance.generateClinicalPdf(meals: [meal]);
      expect(pdfBytes.length, greaterThan(500));
      expect(String.fromCharCodes(pdfBytes.take(4)), equals('%PDF'));

      final csv = ClinicalExcelExportService.instance.generateClinicalCsv(meals: [meal]);
      expect(csv, contains('Salmón al horno'));

      final longMd = '## Added\n${List.generate(30, (i) => '- Feature item number $i with extra details for isolate parsing.').join('\n')}';
      final parsed = await ChangelogParser.parseAsync(longMd);
      expect(parsed.sections.single.items.length, equals(30));
    });

    test('GitHubReleaseModel extracts sha256 digest from APK asset metadata', () {
      final release = GitHubReleaseModel.fromJson(const {
        'tag_name': 'v1.10.0',
        'name': 'v1.10.0',
        'body': 'Notes',
        'html_url': 'https://github.com/releases/v1.10.0',
        'published_at': '2026-12-28T00:00:00Z',
        'assets': [
          {
            'name': 'app.apk',
            'browser_download_url': 'https://github.com/app.apk',
            'size': 1234,
            'digest': 'sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          },
        ],
      });
      expect(release.apkSha256, equals('a' * 64));
      final roundTrip = GitHubReleaseModel.fromCacheJson(release.toJson());
      expect(roundTrip.apkSha256, equals('a' * 64));
    });

    test('AppUpdateService sends If-None-Match and reuses cached release on HTTP 304', () async {
      String? sentIfNoneMatch;
      var call = 0;
      final body = json.encode({
        'tag_name': 'v1.10.0',
        'name': 'v1.10.0',
        'body': 'Release notes',
        'html_url': 'https://github.com/release/v1.10.0',
        'published_at': '2026-12-28T00:00:00Z',
        'assets': const [],
      });

      final client = _StubHttpClient((req) async {
        call++;
        sentIfNoneMatch = req.headers['If-None-Match'];
        if (call == 1) {
          return http.StreamedResponse(Stream.value(utf8.encode(body)), 200, headers: {'etag': '"etag-v110"'});
        }
        return http.StreamedResponse(const Stream.empty(), 304, headers: {'etag': '"etag-v110"'});
      });

      final service = AppUpdateService(client: client);
      final first = await service.checkLatestRelease();
      expect(first?.tagName, equals('v1.10.0'));

      // Simulate expired cache timestamp so a conditional GET is issued.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('latest_release_cache_ts', DateTime.now().subtract(const Duration(hours: 25)).millisecondsSinceEpoch);

      final second = await service.checkLatestRelease();
      expect(sentIfNoneMatch, equals('"etag-v110"'));
      expect(second?.tagName, equals('v1.10.0'));
      expect(call, equals(2));
    });

    test('downloadApk verifies SHA-256, deletes tampered files, and prunes old APKs', () async {
      final tempDir = Directory.systemTemp.createTempSync('apk_sec_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final oldApk = File(path.join(tempDir.path, 'update_v1.8.0.apk'))..writeAsBytesSync([1, 2, 3]);
      final payload = utf8.encode('valid-apk-binary-payload');
      final validSha = sha256Hex(payload);

      final client = _StubHttpClient((_) async => http.StreamedResponse(Stream.value(payload), 200, contentLength: payload.length));
      final service = AppUpdateService(client: client, baseDirectoryProvider: () async => tempDir);

      final file = await service.downloadApk(
        downloadUrl: 'https://github.com/valid.apk',
        versionTag: 'v1.10.0',
        destinationDirectory: tempDir,
        expectedSha256: validSha,
      );
      expect(file.existsSync(), isTrue);
      expect(oldApk.existsSync(), isFalse);

      // Tampered checksum deletes downloaded file and throws FileSystemException.
      await expectLater(
        () => service.downloadApk(
          downloadUrl: 'https://github.com/tampered.apk',
          versionTag: 'v1.10.1',
          destinationDirectory: tempDir,
          expectedSha256: 'b' * 64,
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(File(path.join(tempDir.path, 'update_v1.10.1.apk')).existsSync(), isFalse);
      expect(AppUpdateSecurityHelper.normalizeSha256('SHA256:${'C' * 64}'), equals('c' * 64));
    });

    test('ReleasesCacheStore writes payload to file instead of SharedPreferences when directory provided', () async {
      final tempDir = Directory.systemTemp.createTempSync('rel_cache_file_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final store = ReleasesCacheStore(cacheDirectoryProvider: () async => tempDir);
      final model = GitHubReleaseModel(
        tagName: 'v1.10.0',
        title: 'v1.10.0',
        releaseNotes: 'Big notes',
        publishedAt: DateTime(2026, 12, 28),
        htmlUrl: 'https://github.com/release/v1.10.0',
      );

      await store.write([model], etag: '"e1"');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ReleasesCacheStore.cacheKey), isNull);
      expect(prefs.getString(ReleasesCacheStore.cacheEtagKey), equals('"e1"'));
      expect(File(path.join(tempDir.path, ReleasesCacheStore.cacheFileName)).existsSync(), isTrue);

      final loaded = await store.read();
      expect(loaded.releases.single.tagName, equals('v1.10.0'));
      expect(loaded.etag, equals('"e1"'));
    });
  });
}
