import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/interfaces/app_installer_service_interface.dart';
import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/features/settings_profile/widgets/in_app_update_dialog.dart';
import 'package:http/http.dart' as http;

class _MockUpdateService implements IAppUpdateService {
  bool downloadCalled = false;
  String? lastDownloadUrl;
  String? lastExpectedSha256;
  String? lastAssetKey;
  List<String> supportedAbis;
  UpdateDownloadProgressCallback? capturedProgress;

  _MockUpdateService({this.supportedAbis = const []});

  @override
  Future<GitHubReleaseModel?> checkLatestRelease() async => null;

  @override
  Future<List<GitHubReleaseModel>> fetchReleases({
    int perPage = 15,
    bool forceRefresh = false,
  }) async => const [];

  @override
  bool isUpdateAvailable(String currentVersion, String latestTag) => true;

  @override
  Future<List<String>> getSupportedAbis() async => supportedAbis;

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
    downloadCalled = true;
    lastDownloadUrl = downloadUrl;
    lastExpectedSha256 = expectedSha256;
    lastAssetKey = assetKey;
    capturedProgress = onProgress;
    onProgress?.call(0.5, 20971520, 41943040);
    return File('/tmp/test_update.apk');
  }
}

class _SlowMockUpdateService implements IAppUpdateService {
  final Completer<File> completer = Completer<File>();

  @override
  Future<GitHubReleaseModel?> checkLatestRelease() async => null;

  @override
  Future<List<GitHubReleaseModel>> fetchReleases({
    int perPage = 15,
    bool forceRefresh = false,
  }) async => const [];

  @override
  bool isUpdateAvailable(String currentVersion, String latestTag) => true;

  @override
  Future<List<String>> getSupportedAbis() async => const [];

  @override
  Future<File> downloadApk({
    required String downloadUrl,
    required String versionTag,
    UpdateDownloadProgressCallback? onProgress,
    http.Client? client,
    Directory? destinationDirectory,
    String? expectedSha256,
    String? assetKey,
  }) {
    onProgress?.call(0.2, 1000, 5000);
    return completer.future;
  }
}

class _FailingMockUpdateService implements IAppUpdateService {
  final Exception errorToThrow;
  _FailingMockUpdateService(this.errorToThrow);

  @override
  Future<GitHubReleaseModel?> checkLatestRelease() async => null;

  @override
  Future<List<GitHubReleaseModel>> fetchReleases({
    int perPage = 15,
    bool forceRefresh = false,
  }) async => const [];

  @override
  bool isUpdateAvailable(String currentVersion, String latestTag) => true;

  @override
  Future<List<String>> getSupportedAbis() async => const [];

  @override
  Future<File> downloadApk({
    required String downloadUrl,
    required String versionTag,
    UpdateDownloadProgressCallback? onProgress,
    http.Client? client,
    Directory? destinationDirectory,
    String? expectedSha256,
    String? assetKey,
  }) async => throw errorToThrow;
}

class _MockInstallerService implements IAppInstallerService {
  String? installedPath;
  String? openedWebUrl;

  @override
  Future<bool> installApk(String filePath) async {
    installedPath = filePath;
    return true;
  }

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<bool> openInstallPermissionSettings() async => true;

  @override
  Future<bool> openWebRelease(String url) async {
    openedWebUrl = url;
    return true;
  }
}

void main() {
  group('InAppUpdateDialog Widget Tests', () {
    final testRelease = GitHubReleaseModel(
      tagName: 'v1.3.0',
      title: 'v1.3.0 - Microinteracciones y Auto-Actualizador',
      releaseNotes: '### Novedades\n- Auto actualizador nativo\n- Animaciones elásticas',
      apkDownloadUrl: 'https://github.com/owner/repo/releases/download/v1.3.0/app-release.apk',
      apkSizeBytes: 41943040,
      publishedAt: DateTime.now(),
      htmlUrl: 'https://github.com/owner/repo/releases/tag/v1.3.0',
    );

    testWidgets('renders dialog with release notes, version tag, and action buttons', (tester) async {
      final mockUpdate = _MockUpdateService();
      final mockInstaller = _MockInstallerService();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InAppUpdateDialog(
              release: testRelease,
              updateService: mockUpdate,
              installerService: mockInstaller,
            ),
          ),
        ),
      );

      expect(find.text('Actualización Disponible'), findsOneWidget);
      expect(find.text('v1.3.0'), findsOneWidget);
      expect(find.textContaining('40.0 MB'), findsOneWidget);
      expect(find.textContaining('Auto actualizador nativo'), findsOneWidget);
      expect(find.byKey(const Key('start_in_app_update_button')), findsOneWidget);
      expect(find.text('Actualizar Ahora'), findsOneWidget);
      expect(find.text('Más tarde'), findsOneWidget);
      expect(find.text('Ver en GitHub'), findsOneWidget);
    });

    testWidgets('tapping Actualizar Ahora triggers download and calls installApk upon completion', (tester) async {
      final mockUpdate = _MockUpdateService();
      final mockInstaller = _MockInstallerService();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InAppUpdateDialog(
              release: testRelease,
              updateService: mockUpdate,
              installerService: mockInstaller,
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('start_in_app_update_button')));
      await tester.pumpAndSettle();

      expect(mockUpdate.downloadCalled, isTrue);
      expect(mockInstaller.installedPath, equals('/tmp/test_update.apk'));
    });

    testWidgets('tapping Abrir en Navegador when no APK asset invokes openWebRelease', (tester) async {
      final noApkRelease = GitHubReleaseModel(
        tagName: 'v1.3.0',
        title: 'Release Title',
        releaseNotes: 'Notas',
        publishedAt: DateTime.now(),
        htmlUrl: 'https://github.com/owner/repo/releases/tag/v1.3.0',
      );
      final mockUpdate = _MockUpdateService();
      final mockInstaller = _MockInstallerService();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InAppUpdateDialog(
              release: noApkRelease,
              updateService: mockUpdate,
              installerService: mockInstaller,
            ),
          ),
        ),
      );

      expect(find.text('Abrir en Navegador'), findsOneWidget);
      await tester.tap(find.text('Abrir en Navegador'));
      await tester.pumpAndSettle();

      expect(mockInstaller.openedWebUrl, equals('https://github.com/owner/repo/releases/tag/v1.3.0'));
      expect(mockUpdate.downloadCalled, isFalse);
    });

    testWidgets('tapping Cancelar descarga pauses/cancels download gracefully', (tester) async {
      final slowMock = _SlowMockUpdateService();
      final mockInstaller = _MockInstallerService();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InAppUpdateDialog(
              release: testRelease,
              updateService: slowMock,
              installerService: mockInstaller,
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('start_in_app_update_button')));
      await tester.pump();

      expect(find.byKey(const Key('cancel_download_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('cancel_download_button')));
      await tester.pump();

      expect(find.textContaining('cancelada'), findsOneWidget);
      expect(find.byKey(const Key('start_in_app_update_button')), findsOneWidget);
    });

    testWidgets('sanitizes long presigned AWS/Azure URLs from error messages', (tester) async {
      final failingMock = _FailingMockUpdateService(
        HttpException(
          'Fallo al descargar el archivo APK (HTTP 403)',
          uri: Uri.parse('https://objects.githubusercontent.com/github-production-release-asset-2e65be/12345?AWSAccessKeyId=AKIAIOSFODNN7EXAMPLE&Signature=vjbyPxybdZaNmGa%2ByT272YEAiv4%3D'),
        ),
      );
      final mockInstaller = _MockInstallerService();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InAppUpdateDialog(
              release: testRelease,
              updateService: failingMock,
              installerService: mockInstaller,
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('start_in_app_update_button')));
      await tester.pumpAndSettle();

      expect(find.text('Fallo al descargar el archivo APK (HTTP 403)'), findsOneWidget);
      expect(find.textContaining('AWSAccessKeyId'), findsNothing);
      expect(find.textContaining('objects.githubusercontent.com'), findsNothing);
    });

    testWidgets('displays selected ABI badge, passes sha256/assetKey, and renders cleanly at 360dp', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final armSha = 'a' * 64;
      final splitRelease = GitHubReleaseModel.fromJson({
        'tag_name': 'v1.10.2',
        'name': 'v1.10.2',
        'body': '',
        'html_url': 'https://github.com/owner/repo/releases/tag/v1.10.2',
        'published_at': '2026-12-29T00:00:00Z',
        'assets': [
          {'name': 'Victor-Engineer-Food-Tracker-Android-arm64-v8a.apk', 'browser_download_url': 'https://example.com/arm64.apk', 'size': 31457280, 'digest': 'sha256:$armSha'},
          {'name': 'Victor-Engineer-Food-Tracker-Android.apk', 'browser_download_url': 'https://example.com/universal.apk', 'size': 83886080, 'digest': 'sha256:${'b' * 64}'},
        ],
      });
      final mockUpdate = _MockUpdateService(supportedAbis: const ['arm64-v8a', 'armeabi-v7a']);
      final mockInstaller = _MockInstallerService();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InAppUpdateDialog(release: splitRelease, updateService: mockUpdate, installerService: mockInstaller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('update_abi_badge')), findsOneWidget);
      expect(find.text('arm64-v8a'), findsOneWidget);
      expect(find.textContaining('30.0 MB'), findsOneWidget);
      expect(find.text('Sin notas en esta versión.'), findsOneWidget);
      expect(find.text('v1.10.2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('start_in_app_update_button')));
      await tester.pumpAndSettle();

      expect(mockUpdate.lastDownloadUrl, equals('https://example.com/arm64.apk'));
      expect(mockUpdate.lastAssetKey, equals('arm64-v8a'));
      expect(mockUpdate.lastExpectedSha256, equals(armSha));
    });

    testWidgets('showInAppUpdateDialog is barrierDismissible when idle', (tester) async {
      final mockUpdate = _MockUpdateService();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showInAppUpdateDialog(
                  ctx,
                  release: testRelease,
                  updateService: mockUpdate,
                  installerService: _MockInstallerService(),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(InAppUpdateDialog), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(InAppUpdateDialog), findsNothing);
    });
  });
}
