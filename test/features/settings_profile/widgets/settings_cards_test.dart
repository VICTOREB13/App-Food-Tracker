import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/constants/app_constants.dart';
import 'package:food_tracker/core/interfaces/app_installer_service_interface.dart';
import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/features/settings_profile/widgets/app_update_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/database_maintenance_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/in_app_update_dialog.dart';
import 'package:food_tracker/features/settings_profile/widgets/json_file_picker_dialog.dart';
import 'package:food_tracker/features/settings_profile/widgets/language_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/storage_mode_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _SettingsFakeSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => data[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value != null) {
      data[key] = value;
    } else {
      data.remove(key);
    }
  }
}

class _UpdateCardFakeService implements IAppUpdateService {
  final GitHubReleaseModel? releaseToReturn;
  final bool updateAvailable;

  _UpdateCardFakeService({this.releaseToReturn, this.updateAvailable = false});

  @override
  Future<GitHubReleaseModel?> checkLatestRelease() async => releaseToReturn;

  @override
  Future<List<GitHubReleaseModel>> fetchReleases({
    int perPage = 15,
    bool forceRefresh = false,
  }) async => releaseToReturn != null ? [releaseToReturn!] : const [];

  @override
  bool isUpdateAvailable(String currentVersion, String latestTag) => updateAvailable;

  @override
  Future<List<String>> getSupportedAbis() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UpdateCardFakeInstallerService implements IAppInstallerService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapSettings(Widget child, {Locale? locale}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: locale != null ? AppLocalizations.localizationsDelegates : null,
    supportedLocales:
        locale != null ? AppLocalizations.supportedLocales : const <Locale>[Locale('en', 'US')],
    home: Scaffold(body: child),
  );
}

void main() {
  group('LanguageSelectorCard Widget Tests', () {
    testWidgets('renders language options and updates controller on tap', (tester) async {
      final controller = SettingsController();

      await tester.pumpWidget(_wrapSettings(LanguageSelectorCard(controller: controller)));

      expect(find.text('IDIOMA / LANGUAGE'), findsOneWidget);
      expect(find.text('Español'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(controller.currentLocale?.languageCode, equals('en'));

      await tester.tap(find.text('Español'));
      await tester.pumpAndSettle();
      expect(controller.currentLocale?.languageCode, equals('es'));
    });
  });

  group('StorageModeCard Widget Tests', () {
    late _SettingsFakeSecureStorage fakeStorage;

    setUp(() {
      fakeStorage = _SettingsFakeSecureStorage();
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(fakeStorage));
      SettingsController.resetInstance();
    });

    tearDown(() {
      SecureStorageService.resetInstance();
    });

    testWidgets('renders storage mode options and toggles between public and private', (tester) async {
      final controller = SettingsController.instance;
      expect(controller.storageMode, equals(StorageMode.public));

      await tester.pumpWidget(
        _wrapSettings(const SingleChildScrollView(child: StorageModeCard())),
      );

      expect(find.text('ALMACENAMIENTO DE FOTOS'), findsOneWidget);
      expect(find.text('Público (Galería)'), findsOneWidget);
      expect(find.text('Privado (Aislado)'), findsOneWidget);

      await tester.tap(find.text('Privado (Aislado)'));
      await tester.pumpAndSettle();
      expect(controller.storageMode, equals(StorageMode.private));

      await tester.tap(find.text('Público (Galería)'));
      await tester.pumpAndSettle();
      expect(controller.storageMode, equals(StorageMode.public));
    });

    testWidgets('renders storage mode in English when locale is en', (tester) async {
      await tester.pumpWidget(
        _wrapSettings(
          const SingleChildScrollView(child: StorageModeCard()),
          locale: const Locale('en'),
        ),
      );

      expect(find.text('PHOTO STORAGE'), findsOneWidget);
      expect(find.text('Public (Gallery)'), findsOneWidget);
      expect(find.text('Private (Isolated)'), findsOneWidget);
    });
  });

  group('AppUpdateCard Widget Tests', () {
    testWidgets('renders current version and allows manual update check', (tester) async {
      final fakeService = _UpdateCardFakeService(updateAvailable: false);

      await tester.pumpWidget(
        _wrapSettings(
          AppUpdateCard(
            currentVersion: '1.3.0',
            updateService: fakeService,
            installerService: _UpdateCardFakeInstallerService(),
          ),
        ),
      );

      expect(find.text('Actualizaciones de la Aplicación'), findsOneWidget);
      expect(find.textContaining('v1.3.0'), findsOneWidget);
      expect(find.byKey(const Key('check_updates_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('check_updates_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Tu versión (v1.3.0) está al día'), findsOneWidget);
    });

    testWidgets('shows InAppUpdateDialog when update is available', (tester) async {
      final release = GitHubReleaseModel(
        tagName: 'v1.4.0',
        title: 'v1.4.0 - Major features',
        releaseNotes: 'Notas de la versión',
        publishedAt: DateTime.now(),
        htmlUrl: 'https://example.com',
      );
      final fakeService = _UpdateCardFakeService(
        releaseToReturn: release,
        updateAvailable: true,
      );

      await tester.pumpWidget(
        _wrapSettings(
          AppUpdateCard(
            currentVersion: '1.3.0',
            updateService: fakeService,
            installerService: _UpdateCardFakeInstallerService(),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('check_updates_button')));
      await tester.pumpAndSettle();

      expect(find.byType(InAppUpdateDialog), findsOneWidget);
      expect(find.text('v1.4.0'), findsOneWidget);
    });

    testWidgets('defaults to canonical AppConstants.appVersion when omitted', (tester) async {
      final fakeService = _UpdateCardFakeService(updateAvailable: false);

      await tester.pumpWidget(
        _wrapSettings(
          AppUpdateCard(
            updateService: fakeService,
            installerService: _UpdateCardFakeInstallerService(),
          ),
        ),
      );

      expect(find.textContaining('v${AppConstants.appVersion}'), findsOneWidget);
    });
  });

  group('JsonFilePickerDialog Widget Tests', () {
    testWidgets('renders native file picker button and cancel button', (tester) async {
      await tester.pumpWidget(
        _wrapSettings(
          JsonFilePickerDialog(
            onRestoreFile: (file) async => <String, int>{'meals': 5, 'pantry': 2, 'weights': 1},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Importar Respaldo JSON'), findsOneWidget);
      expect(find.byKey(const Key('native_file_picker_button')), findsOneWidget);
      expect(find.text('Seleccionar Archivo JSON'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
      expect(find.byKey(const Key('confirm_restore_button')), findsOneWidget);

      final confirmBtn = tester.widget<ElevatedButton>(
        find.byKey(const Key('confirm_restore_button')),
      );
      expect(confirmBtn.onPressed, isNull);
    });

    testWidgets('cancel button closes dialog', (tester) async {
      await tester.pumpWidget(
        _wrapSettings(
          Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => showDialog(
                context: ctx,
                builder: (_) => JsonFilePickerDialog(
                  onRestoreFile: (File file) async => {},
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Importar Respaldo JSON'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Importar Respaldo JSON'), findsNothing);
    });
  });

  group('DatabaseMaintenanceCard Health & Portion Memory Tests', () {
    testWidgets('omits WAL, integrity pill, and clear button when absent', (tester) async {
      await tester.pumpWidget(
        _wrapSettings(
          DatabaseMaintenanceCard(
            stats: const {'meals_count': 4, 'pantry_count': 2, 'file_size_kb': '64.0'},
            isLoading: false,
            onOptimize: () {},
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('db_wal_pill')), findsNothing);
      expect(find.byKey(const Key('db_integrity_pill')), findsNothing);
      expect(find.byKey(const Key('clear_portion_memory_button')), findsNothing);
    });

    testWidgets('renders WAL size, OK/warning pills, and >=48dp clear memory button at 320dp', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      bool cleared = false;
      await tester.pumpWidget(
        _wrapSettings(
          DatabaseMaintenanceCard(
            stats: const {
              'meals_count': 12,
              'pantry_count': 5,
              'file_size_kb': '128.0',
              'wal_size_kb': '16.5',
              'quick_check_ok': true,
            },
            isLoading: false,
            onOptimize: () {},
            onClearPortionMemory: () => cleared = true,
          ),
          locale: const Locale('es'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('WAL: 16.5 KB'), findsOneWidget);
      expect(find.text('Integridad OK'), findsOneWidget);
      final clearBtn = find.byKey(const Key('clear_portion_memory_button'));
      expect(tester.getSize(clearBtn).height, greaterThanOrEqualTo(48));
      await tester.tap(clearBtn);
      expect(cleared, isTrue);

      await tester.pumpWidget(
        _wrapSettings(
          DatabaseMaintenanceCard(
            stats: const {
              'meals_count': 12,
              'pantry_count': 5,
              'file_size_kb': '128.0',
              'wal_size_kb': '32.0',
              'quick_check_ok': false,
            },
            isLoading: false,
            onOptimize: () {},
            onClearPortionMemory: () {},
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Check DB'), findsOneWidget);
      expect(find.text('Clear portion memory'), findsOneWidget);
    });
  });
}
