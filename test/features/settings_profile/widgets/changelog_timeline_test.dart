import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/interfaces/app_installer_service_interface.dart';
import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';
import 'package:food_tracker/features/settings_profile/changelog_timeline.view.dart';
import 'package:food_tracker/features/settings_profile/widgets/app_update_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/in_app_update_dialog.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

class _FakeUpdateService implements IAppUpdateService {
  final Future<List<GitHubReleaseModel>> Function(bool forceRefresh) handler;
  int fetchCalls = 0;
  bool lastForceRefresh = false;

  _FakeUpdateService(this.handler);

  @override
  Future<GitHubReleaseModel?> checkLatestRelease() async => null;

  @override
  Future<List<GitHubReleaseModel>> fetchReleases({
    int perPage = 15,
    bool forceRefresh = false,
  }) {
    fetchCalls++;
    lastForceRefresh = forceRefresh;
    return handler(forceRefresh);
  }

  @override
  bool isUpdateAvailable(String currentVersion, String latestTag) =>
      latestTag.contains('1.7.0');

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
  }) => throw UnimplementedError();
}

class _FakeInstallerService implements IAppInstallerService {
  String? openedUrl;

  @override
  Future<bool> installApk(String filePath) async => true;

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<bool> openInstallPermissionSettings() async => true;

  @override
  Future<bool> openWebRelease(String url) async {
    openedUrl = url;
    return true;
  }
}

void main() {
  const sampleSha =
      'a1b2c3d4e5f60718293a4b5c6d7e8f90123456789abcdef0123456789abcdef0';

  final sampleReleases = [
    GitHubReleaseModel(
      tagName: 'v1.7.0-beta.1',
      title: 'v1.7.0 Beta',
      releaseNotes: '''
### Added
- **Timeline** visual en app

<details>
<summary>Detalles técnicos</summary>
| `app.apk` | 41.2 MB | `$sampleSha` |
</details>
''',
      apkDownloadUrl: 'https://example.com/v1.7.0.apk',
      apkSizeBytes: 43201331,
      publishedAt: DateTime(2026, 12, 22),
      htmlUrl: 'https://github.com/example/releases/v1.7.0-beta.1',
      isPrerelease: true,
    ),
    GitHubReleaseModel(
      tagName: 'v1.6.0',
      title: 'Allo local-first',
      releaseNotes: '### Changed\n- Tipografía local',
      publishedAt: DateTime(2026, 12, 10),
      htmlUrl: 'https://github.com/example/releases/v1.6.0',
    ),
  ];

  setUpAll(() async {
    await initializeDateFormatting('es', null);
    await initializeDateFormatting('en', null);
  });

  Widget wrap(Widget child, {ThemeData? theme}) {
    return MaterialApp(
      theme: theme ?? AppTheme.darkTheme,
      themeAnimationDuration: Duration.zero,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('es'),
      home: child,
    );
  }

  testWidgets('shows loading ring while releases are pending', (tester) async {
    final completer = Completer<List<GitHubReleaseModel>>();
    final service = _FakeUpdateService((_) => completer.future);

    await tester.pumpWidget(
      wrap(
        ChangelogTimelineView(
          currentVersion: '1.6.0',
          updateService: service,
          installerService: _FakeInstallerService(),
        ),
      ),
    );

    expect(find.byType(VeLoadingRing), findsOneWidget);
    completer.complete(const []);
    await tester.pumpAndSettle();
  });

  testWidgets('renders badges, filters prereleases, and expands older tile',
      (tester) async {
    final service = _FakeUpdateService((_) async => sampleReleases);
    await tester.pumpWidget(
      wrap(
        ChangelogTimelineView(
          currentVersion: '1.6.0',
          updateService: service,
          installerService: _FakeInstallerService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('v1.7.0-beta.1'), findsOneWidget);
    expect(find.text('v1.6.0'), findsOneWidget);
    expect(find.text('Nueva'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Instalada'), findsOneWidget);

    final techToggle = find.byKey(const Key('changelog_technical_details_toggle'));
    await tester.ensureVisible(techToggle);
    await tester.tap(techToggle);
    await tester.pumpAndSettle();
    expect(find.text(sampleSha), findsOneWidget);
    expect(find.byKey(const Key('copy_sha256_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('filter_stable_releases')));
    await tester.pumpAndSettle();
    expect(find.text('v1.7.0-beta.1'), findsNothing);
    expect(find.text('v1.6.0'), findsOneWidget);

    final olderToggle = find.byKey(const Key('release_tile_toggle_v1.6.0'));
    await tester.ensureVisible(olderToggle);
    await tester.tap(olderToggle);
    await tester.pumpAndSettle();
    expect(find.text('Tipografía local'), findsOneWidget);

    await tester.tap(find.byKey(const Key('filter_all_releases')));
    await tester.pumpAndSettle();
    expect(find.text('v1.7.0-beta.1'), findsOneWidget);
  });

  testWidgets('shows empty state when no releases are returned', (tester) async {
    final service = _FakeUpdateService((_) async => const []);
    await tester.pumpWidget(
      wrap(
        ChangelogTimelineView(
          currentVersion: '1.6.0',
          updateService: service,
          installerService: _FakeInstallerService(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin versiones'), findsOneWidget);
  });

  testWidgets('shows error state and retries with forceRefresh', (tester) async {
    var shouldFail = true;
    final service = _FakeUpdateService((_) async {
      if (shouldFail) {
        shouldFail = false;
        throw const SocketException('offline');
      }
      return sampleReleases;
    });

    await tester.pumpWidget(
      wrap(
        ChangelogTimelineView(
          currentVersion: '1.6.0',
          updateService: service,
          installerService: _FakeInstallerService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No se pudieron cargar las versiones.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('changelog_retry_button')));
    await tester.pumpAndSettle();

    expect(service.fetchCalls, equals(2));
    expect(service.lastForceRefresh, isTrue);
    expect(find.text('v1.7.0-beta.1'), findsOneWidget);
  });

  testWidgets('renders cleanly in light mode at 320 dp width without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeUpdateService((_) async => sampleReleases);
    await tester.pumpWidget(
      wrap(
        ChangelogTimelineView(
          currentVersion: '1.6.0',
          updateService: service,
          installerService: _FakeInstallerService(),
        ),
        theme: AppTheme.lightTheme,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Historial de Versiones'), findsOneWidget);
  });

  testWidgets('InAppUpdateDialog renders parsed sections and hides SHA details',
      (tester) async {
    final service = _FakeUpdateService((_) async => sampleReleases);
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: InAppUpdateDialog(
            release: sampleReleases.first,
            updateService: service,
            installerService: _FakeInstallerService(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Añadido'), findsOneWidget);
    expect(find.text(sampleSha), findsNothing);
    expect(find.byKey(const Key('changelog_technical_details_toggle')), findsOneWidget);
  });

  testWidgets('AppUpdateCard opens ChangelogTimelineView on button tap',
      (tester) async {
    final service = _FakeUpdateService((_) async => sampleReleases);
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: AppUpdateCard(
            currentVersion: '1.6.0',
            updateService: service,
            installerService: _FakeInstallerService(),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('view_changelog_button')));
    await tester.pumpAndSettle();

    expect(find.byType(ChangelogTimelineView), findsOneWidget);
    expect(find.text('v1.7.0-beta.1'), findsOneWidget);
  });
}
