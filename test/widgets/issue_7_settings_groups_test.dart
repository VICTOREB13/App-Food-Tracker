import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/ports/database_port.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/features/settings_profile/widgets/gemini_model_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/settings_group_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/settings_row_tile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

class _FakeFlutterSecureStorage extends Fake implements FlutterSecureStorage {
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

class _FakeUserProfileDao extends Fake implements IUserProfileDao {
  @override
  Future<UserProfile?> getUserProfile() async => null;
}

class _FakeDatabasePort extends Fake implements IDatabasePort {
  final IUserProfileDao _profileDao = _FakeUserProfileDao();

  @override
  IUserProfileDao get userProfileDao => _profileDao;

  @override
  Future<Map<String, dynamic>> getDatabaseStats() async => const {
        'meals_count': 12,
        'pantry_count': 4,
        'file_size_kb': '128.0',
      };
}

class _FakeSecureStoragePort extends Fake implements ISecureStoragePort {
  @override
  Future<StorageMode> getStorageMode() async => StorageMode.public;
  @override
  Future<String?> getGeminiApiKey() async => null;
  @override
  Future<String?> getSelectedGeminiModel() async => null;
  @override
  Future<String?> getUsdaApiKey() async => null;
  @override
  Future<DailyGoals> getDailyGoals() async => const DailyGoals();
  @override
  Future<AiInferenceProvider> getAiInferenceProvider() async => AiInferenceProvider.gemini;
  @override
  Future<String?> getApiKeyForProvider(AiInferenceProvider provider) async => null;
  @override
  Future<String?> getModelForProvider(AiInferenceProvider provider) async => null;
}

void main() {
  const sampleModels = [
    GeminiModelInfo(
      name: 'gemini-2.5-flash',
      displayName: 'Gemini 2.5 Flash',
      description: 'Fast multimodal model',
      isRecommended: true,
      recommendationLabel: 'Fast',
      inputTokenLimit: 1048576,
    ),
  ];

  late SettingsProfileController controller;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SecureStorageService.setMockInstance(
      SecureStorageService.withStorage(_FakeFlutterSecureStorage()),
    );
    controller = SettingsProfileController(
      secureStoragePort: _FakeSecureStoragePort(),
      databasePort: _FakeDatabasePort(),
      userProfileDao: _FakeUserProfileDao(),
    );
    SettingsProfileController.setMockInstance(controller);
    await ThemeManager.instance.setThemeMode(ThemeMode.dark);
  });

  tearDown(() async {
    await ThemeManager.instance.setThemeMode(ThemeMode.dark);
    SettingsProfileController.resetInstance();
    controller.dispose();
    SecureStorageService.resetInstance();
  });

  Widget wrap({
    Key? key,
    required Widget child,
    Locale locale = const Locale('es'),
    ThemeMode themeMode = ThemeMode.dark,
  }) {
    return MaterialApp(
      key: key,
      locale: locale,
      themeMode: themeMode,
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeAnimationDuration: Duration.zero,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );
  }

  group('Issue #7 iOS-style grouped settings', () {
    testWidgets('renders all 3 SettingsGroupCard headers cleanly at 320dp in light and dark', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await ThemeManager.instance.setThemeMode(mode);
        await tester.pumpWidget(
          wrap(
            key: ValueKey(mode),
            themeMode: mode,
            child: SettingsProfileView(controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('PERFIL Y METAS'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Overflow at top in $mode');

        final listScrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(find.text('IA Y PROVEEDORES'), 300, scrollable: listScrollable);
        expect(find.text('IA Y PROVEEDORES'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Overflow at AI group in $mode');

        await tester.scrollUntilVisible(find.text('APP Y DATOS'), 300, scrollable: listScrollable);
        expect(find.text('APP Y DATOS'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Overflow at App group in $mode');
      }
    });

    testWidgets('SettingsRowTile enforces >= 48dp height and fires onTap', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(
          child: Scaffold(
            body: SettingsGroupCard(
              title: 'Perfil y Metas',
              children: [
                SettingsRowTile(
                  icon: Icons.palette_outlined,
                  title: 'Theme',
                  subtitle: 'Dark',
                  trailingValue: 'Obsidian Zinc',
                  onTap: () => tapped = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final size = tester.getSize(find.byType(SettingsRowTile));
      expect(size.height, greaterThanOrEqualTo(48));

      await tester.tap(find.byType(SettingsRowTile));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('ThemeMode.system resolves effective dark and light icon/label via isEffectiveDark', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await ThemeManager.instance.setThemeMode(ThemeMode.system);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpWidget(
        wrap(
          key: const ValueKey('system-dark'),
          locale: const Locale('en'),
          themeMode: ThemeMode.system,
          child: SettingsProfileView(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.light_mode_outlined)),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(find.text('System (Dark)'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('System (Dark)'), findsOneWidget);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpWidget(
        wrap(
          key: const ValueKey('system-light'),
          locale: const Locale('en'),
          themeMode: ThemeMode.system,
          child: SettingsProfileView(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.dark_mode_outlined)),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(find.text('System (Light)'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('System (Light)'), findsOneWidget);
    });

    testWidgets('GeminiModelSelectorCard renders localized EN/ES labels and >= 48dp refresh button', (tester) async {
      await tester.pumpWidget(
        wrap(
          locale: const Locale('en'),
          child: Scaffold(
            body: SingleChildScrollView(
              child: GeminiModelSelectorCard(
                apiKey: 'AIzaSyTestKey',
                selectedModel: 'gemini-2.5-flash',
                models: sampleModels,
                onRefresh: () async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('THINKING LEVEL'), findsOneWidget);
      expect(find.text('MAX OUTPUT TOKENS'), findsOneWidget);

      final refreshSize = tester.getSize(find.byType(IconButton));
      expect(refreshSize.width, greaterThanOrEqualTo(48));
      expect(refreshSize.height, greaterThanOrEqualTo(48));

      await tester.pumpWidget(
        wrap(
          locale: const Locale('es'),
          child: Scaffold(
            body: SingleChildScrollView(
              child: GeminiModelSelectorCard(
                apiKey: 'AIzaSyTestKey',
                selectedModel: 'gemini-2.5-flash',
                models: sampleModels,
                onRefresh: () async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('NIVEL DE PENSAMIENTO'), findsOneWidget);
      expect(find.text('TOKENS MÁXIMOS DE SALIDA'), findsOneWidget);
    });
  });
}
