import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/core/services/platform/app_update_security_helper.dart';
import 'package:food_tracker/core/services/platform/app_update_service.dart';

class _StubHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  _StubHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);
}

void main() {
  group('GitHubReleaseModel ABI selection & checksum parsing', () {
    final armSha = '1' * 64;
    final armv7Sha = '2' * 64;
    final x64Sha = '3' * 64;
    final univSha = '4' * 64;

    GitHubReleaseModel buildFullRelease({bool useBodyChecksums = false}) =>
        GitHubReleaseModel.fromJson({
          'tag_name': 'v1.10.2',
          'name': 'v1.10.2',
          'body': useBodyChecksums
              ? '''
| `Victor-Engineer-Food-Tracker-Android.apk` | Universal | 82.0 MB | `$univSha` |
| `Victor-Engineer-Food-Tracker-Android-arm64-v8a.apk` | ARM64 | 30.0 MB | `$armSha` |
| `Victor-Engineer-Food-Tracker-Android-armeabi-v7a.apk` | ARMv7 | 28.0 MB | `$armv7Sha` |
| `Victor-Engineer-Food-Tracker-Android-x86_64.apk` | x86_64 | 32.0 MB | `$x64Sha` |
'''
              : 'Release notes',
          'html_url': 'https://github.com/VICTOREB13/App-Food-Tracker/releases/tag/v1.10.2',
          'published_at': '2026-12-29T12:00:00Z',
          'assets': [
            {
              'name': 'Victor-Engineer-Food-Tracker-Android-arm64-v8a.apk',
              'browser_download_url': 'https://example.com/arm64.apk',
              'size': 30000000,
              if (!useBodyChecksums) 'digest': 'sha256:$armSha',
            },
            {
              'name': 'Victor-Engineer-Food-Tracker-Android-armeabi-v7a.apk',
              'browser_download_url': 'https://example.com/armv7.apk',
              'size': 28000000,
              if (!useBodyChecksums) 'digest': 'sha256:$armv7Sha',
            },
            {
              'name': 'Victor-Engineer-Food-Tracker-Android-x86_64.apk',
              'browser_download_url': 'https://example.com/x86_64.apk',
              'size': 32000000,
              if (!useBodyChecksums) 'digest': 'sha256:$x64Sha',
            },
            {
              'name': 'Victor-Engineer-Food-Tracker-Android.apk',
              'browser_download_url': 'https://example.com/universal.apk',
              'size': 82000000,
              if (!useBodyChecksums) 'digest': 'sha256:$univSha',
            },
          ],
        });

    test('selects exact ABI in order for arm64-v8a, armeabi-v7a, x86_64, and falls back to universal', () {
      final release = buildFullRelease();
      expect(release.apkAssets.keys, containsAll(['universal', 'arm64-v8a', 'armeabi-v7a', 'x86_64']));
      expect(release.apkName, equals('Victor-Engineer-Food-Tracker-Android.apk'));
      expect(release.apkDownloadUrl, equals('https://example.com/universal.apk'));

      expect(release.selectAssetForAbis(['arm64-v8a', 'armeabi-v7a'])?.abiKey, equals('arm64-v8a'));
      expect(release.selectAssetForAbis(['armeabi-v7a', 'arm64-v8a'])?.abiKey, equals('armeabi-v7a'));
      expect(release.selectAssetForAbis(['x86_64', 'x86'])?.abiKey, equals('x86_64'));
      expect(release.selectAssetForAbis(['riscv64'])?.abiKey, equals('universal'));
      expect(release.selectAssetForAbis(const [])?.abiKey, equals('universal'));
      expect(release.selectAssetForAbis(const [])?.displayAbi, equals('Universal'));
    });

    test('parses SHA-256 checksums from release body markdown table when asset digest is absent', () {
      final release = buildFullRelease(useBodyChecksums: true);
      expect(release.selectAssetForAbis(['arm64-v8a'])?.sha256, equals(armSha));
      expect(release.selectAssetForAbis(['armeabi-v7a'])?.sha256, equals(armv7Sha));
      expect(release.selectAssetForAbis(['x86_64'])?.sha256, equals(x64Sha));
      expect(release.selectAssetForAbis(['universal'])?.sha256, equals(univSha));
    });

    test('round-trips apkAssets through toJson and fromCacheJson', () {
      final original = buildFullRelease();
      final restored = GitHubReleaseModel.fromCacheJson(original.toJson());
      expect(restored.apkAssets.length, equals(4));
      expect(restored.selectAssetForAbis(['arm64-v8a'])?.sha256, equals(armSha));
      expect(restored.selectAssetForAbis(['x86_64'])?.downloadUrl, equals('https://example.com/x86_64.apk'));
      expect(restored.apkName, equals('Victor-Engineer-Food-Tracker-Android.apk'));
    });

    test('handles legacy single-URL release and rejects incompatible split-only ABI', () {
      final legacy = GitHubReleaseModel(
        tagName: 'v1.2.0',
        title: 'Legacy',
        releaseNotes: '',
        apkDownloadUrl: 'https://example.com/legacy.apk',
        apkSizeBytes: 12345,
        apkSha256: univSha,
        publishedAt: DateTime(2026, 1, 1),
        htmlUrl: 'https://example.com/release',
      );
      final selectedLegacy = legacy.selectAssetForAbis(['arm64-v8a']);
      expect(selectedLegacy?.abiKey, equals('universal'));
      expect(selectedLegacy?.downloadUrl, equals('https://example.com/legacy.apk'));
      expect(selectedLegacy?.sha256, equals(univSha));

      final splitOnly = GitHubReleaseModel.fromJson(const {
        'tag_name': 'v1.10.2',
        'name': 'Split Only',
        'body': '',
        'html_url': 'https://example.com/release',
        'published_at': '2026-12-29T00:00:00Z',
        'assets': [
          {'name': 'app-armeabi-v7a-release.apk', 'browser_download_url': 'https://example.com/armv7.apk', 'size': 100},
        ],
      });
      expect(splitOnly.selectAssetForAbis(['arm64-v8a']), isNull);
      expect(splitOnly.selectAssetForAbis(['armeabi-v7a'])?.abiKey, equals('armeabi-v7a'));
    });
  });

  group('AppUpdateService per-ABI slug naming, isolation & strict SHA-256', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('app_update_abi_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('buildApkFileName produces isolated per-ABI slugs and sanitizes unsafe chars', () {
      expect(AppUpdateSecurityHelper.buildApkFileName('v1.10.2'), equals('update_v1.10.2.apk'));
      expect(AppUpdateSecurityHelper.buildApkFileName('v1.10.2', assetKey: 'arm64-v8a'), equals('update_v1.10.2_arm64-v8a.apk'));
      expect(AppUpdateSecurityHelper.buildApkFileName('v1.10.2', assetKey: 'Universal'), equals('update_v1.10.2_universal.apk'));
      expect(AppUpdateSecurityHelper.buildApkFileName('../v1.10.2', assetKey: 'arm64/v8a'), equals('update_v.._v1.10.2_arm64_v8a.apk'));
    });

    test('does not resume .part bytes belonging to a different ABI', () async {
      final otherPart = File(path.join(tempDir.path, 'update_v1.10.2_armeabi-v7a.apk.part'));
      await otherPart.writeAsBytes(List.filled(256, 7));

      final payload = utf8.encode('arm64-fresh-binary');
      final validSha = sha256Hex(payload);
      String? sentRangeHeader;
      final client = _StubHttpClient((req) async {
        sentRangeHeader = req.headers['Range'];
        return http.StreamedResponse(Stream.value(payload), 200, contentLength: payload.length);
      });

      final service = AppUpdateService(client: client, baseDirectoryProvider: () async => tempDir);
      final downloaded = await service.downloadApk(
        downloadUrl: 'https://example.com/arm64.apk',
        versionTag: 'v1.10.2',
        assetKey: 'arm64-v8a',
        expectedSha256: validSha,
        destinationDirectory: tempDir,
      );

      expect(sentRangeHeader, isNull);
      expect(path.basename(downloaded.path), equals('update_v1.10.2_arm64-v8a.apk'));
      expect(await downloaded.readAsBytes(), equals(payload));
    });

    test('rejects SHA-256 mismatch and malformed non-empty digest by deleting file', () async {
      final payload = utf8.encode('tampered-apk-bytes');
      final client = _StubHttpClient((_) async => http.StreamedResponse(Stream.value(payload), 200, contentLength: payload.length));
      final service = AppUpdateService(client: client, baseDirectoryProvider: () async => tempDir);

      await expectLater(
        () => service.downloadApk(
          downloadUrl: 'https://example.com/bad.apk',
          versionTag: 'v1.10.2',
          assetKey: 'x86_64',
          expectedSha256: 'f' * 64,
          destinationDirectory: tempDir,
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(File(path.join(tempDir.path, 'update_v1.10.2_x86_64.apk')).existsSync(), isFalse);

      await expectLater(
        () => service.downloadApk(
          downloadUrl: 'https://example.com/bad2.apk',
          versionTag: 'v1.10.2',
          assetKey: 'arm64-v8a',
          expectedSha256: 'not-a-valid-sha256',
          destinationDirectory: tempDir,
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(File(path.join(tempDir.path, 'update_v1.10.2_arm64-v8a.apk')).existsSync(), isFalse);
    });

    test('getSupportedAbis returns empty list safely on non-Android host', () async {
      final service = AppUpdateService();
      expect(await service.getSupportedAbis(), isEmpty);
    });

    test('isVersionNewer compares SemVer prerelease identifiers accurately', () {
      expect(AppUpdateSecurityHelper.isVersionNewer('2.0.0-rc.1', 'v2.0.0'), isTrue);
      expect(AppUpdateSecurityHelper.isVersionNewer('2.0.0-rc.1', 'v2.0.0-rc.2'), isTrue);
      expect(AppUpdateSecurityHelper.isVersionNewer('2.0.0-rc.10', 'v2.0.0-rc.2'), isFalse);
      expect(AppUpdateSecurityHelper.isVersionNewer('2.0.0', 'v2.0.0-rc.1'), isFalse);
      expect(AppUpdateSecurityHelper.isVersionNewer('1.10.1', 'v2.0.0-rc.1'), isTrue);
      expect(AppUpdateSecurityHelper.isVersionNewer('2.0.0-alpha.1', 'v2.0.0-beta.1'), isTrue);
    });
  });
}
