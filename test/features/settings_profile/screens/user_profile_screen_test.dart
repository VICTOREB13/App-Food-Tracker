import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/activity_goal_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/biometric_inputs_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/metabolic_summary_bento_card.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeFlutterSecureStorage extends Fake implements FlutterSecureStorage {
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
  }) async {
    return data[key];
  }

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

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    data.remove(key);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  late Database db;
  late FakeFlutterSecureStorage fakeStorage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fakeStorage = FakeFlutterSecureStorage();
    SecureStorageService.setMockInstance(SecureStorageService.withStorage(fakeStorage));

    db = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE user_profile (
              id TEXT PRIMARY KEY,
              name TEXT,
              age INTEGER NOT NULL,
              gender TEXT NOT NULL,
              height REAL NOT NULL,
              weight REAL NOT NULL,
              activity_level TEXT NOT NULL,
              body_goal TEXT NOT NULL,
              estimated_steps INTEGER NOT NULL DEFAULT 8000,
              bmr REAL NOT NULL,
              tdee REAL NOT NULL,
              target_calories REAL NOT NULL,
              target_protein REAL NOT NULL,
              target_carbs REAL NOT NULL,
              target_fat REAL NOT NULL,
              master_prompt TEXT,
              updated_at TEXT NOT NULL
            )
          ''');
        },
      ),
    );
    DatabaseService.instance.setDatabaseForTesting(db);
  });

  tearDown(() async {
    await DatabaseService.instance.closeForTesting();
    SecureStorageService.resetInstance();
  });

  Widget createTestWidget({bool isOnboarding = false, VoidCallback? onSaved}) {
    return MaterialApp(
      theme: ThemeData.dark(),
      home: UserProfileScreen(
        isOnboarding: isOnboarding,
        onProfileSaved: onSaved,
      ),
    );
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpAndSettle();
  }

  group('UserProfileScreen Widget & Interaction Tests', () {
    testWidgets('Renderiza correctamente la pantalla, títulos y tarjetas atómicas', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await pumpScreen(tester);

      // Verifica App Bar
      expect(find.text('Perfil Metabólico'), findsOneWidget);
      expect(find.text('Mifflin-St Jeor & Prompt Maestro'), findsOneWidget);

      // Verifica presencia de las 3 tarjetas modulares
      expect(find.byType(MetabolicSummaryBentoCard), findsOneWidget);
      expect(find.byType(BiometricInputsCard), findsOneWidget);
      expect(find.byType(ActivityGoalSelectorCard), findsOneWidget);

      // Verifica encabezados de las tarjetas
      expect(find.text('RESUMEN METABÓLICO'), findsOneWidget);
      expect(find.text('DATOS BIOMÉTRICOS'), findsOneWidget);
      expect(find.text('ACTIVIDAD Y OBJETIVO'), findsOneWidget);

      // Verifica botón principal
      expect(find.text('Guardar Perfil y Sincronizar Metas'), findsOneWidget);
    });

    testWidgets('Modo Onboarding muestra títulos y botón adaptados', (tester) async {
      await tester.pumpWidget(createTestWidget(isOnboarding: true));
      await pumpScreen(tester);

      expect(find.text('Configura tu Perfil'), findsOneWidget);
      expect(find.text('Paso 1: Parámetros Biológicos y Metas TDEE'), findsOneWidget);
      expect(find.text('Completar Onboarding y Guardar Metas'), findsOneWidget);
    });

    testWidgets('Calcula en tiempo real al alternar género biológico', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await pumpScreen(tester);

      // Por defecto es Masculino
      expect(find.text('Masculino'), findsOneWidget);

      // Tocar opción 'Femenino'
      await tester.tap(find.text('Femenino'));
      await pumpScreen(tester);

      // El resumen metabólico debe recalcularse (BMR femenino es menor debido a -161)
      expect(find.byType(MetabolicSummaryBentoCard), findsOneWidget);
    });

    testWidgets('Calcula en tiempo real al seleccionar otro nivel de actividad', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await pumpScreen(tester);

      // Seleccionar 'Muy Activo (1.725x)'
      final veryActiveTile = find.text('Muy Activo (1.725x)');
      expect(veryActiveTile, findsOneWidget);

      await tester.tap(veryActiveTile);
      await pumpScreen(tester);

      // Verifica que el widget sigue renderizando y responde
      expect(find.byType(MetabolicSummaryBentoCard), findsOneWidget);
    });

    testWidgets('Calcula en tiempo real al seleccionar otro objetivo corporal', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await pumpScreen(tester);

      // Seleccionar 'Ganancia Muscular' (+300 kcal)
      final gainTile = find.text('Ganancia Muscular');
      expect(gainTile, findsOneWidget);

      await tester.tap(gainTile);
      await pumpScreen(tester);

      expect(find.byType(MetabolicSummaryBentoCard), findsOneWidget);
    });

    testWidgets('Guardar perfil persiste en SQLite, SecureStorage y muestra confirmación', (tester) async {
      bool onSavedCalled = false;

      await tester.pumpWidget(createTestWidget(
        onSaved: () => onSavedCalled = true,
      ));
      await pumpScreen(tester);

      // Ingrese datos en los campos limpios
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Victor Engineer');
      await tester.enterText(fields.at(1), '28');
      await tester.enterText(fields.at(2), '175');
      await tester.enterText(fields.at(3), '75');
      await pumpScreen(tester);

      // Tocar botón de guardar
      final saveBtn = find.text('Guardar Perfil y Sincronizar Metas');
      await tester.tap(saveBtn);
      await pumpScreen(tester);

      // Verifica invocación del callback
      expect(onSavedCalled, isTrue);

      // Verifica mensaje SnackBar
      expect(find.text('Perfil metabólico y metas sincronizadas con éxito'), findsOneWidget);

      // Verifica persistencia en SQLite
      final savedProfile = await DatabaseService.instance.getUserProfile();
      expect(savedProfile, isNotNull);
      final profile = savedProfile!;
      expect(profile.name, equals('Victor Engineer'));
      expect(profile.bmr, greaterThan(1000.0));
      expect(profile.masterPrompt, isNotNull);

      // Verifica persistencia en SecureStorage
      final onboardingDone = await SecureStorageService.instance.hasCompletedOnboarding();
      expect(onboardingDone, isTrue);

      final dailyGoals = await SecureStorageService.instance.getDailyGoals();
      expect(dailyGoals.calories, equals(profile.targetCalories));
      expect(dailyGoals.protein, equals(profile.targetProtein));

      final masterPrompt = await SecureStorageService.instance.getMasterPrompt();
      expect(masterPrompt, isNotNull);
      expect(masterPrompt, contains('Victor Engineer'));
    });

    testWidgets('Al cargar perfil existente con metas personalizadas (1597 kcal), no son sobrescritas con la fórmula teórica', (tester) async {
      // Seed UserProfile with custom targets in SQLite
      await DatabaseService.instance.saveUserProfile(
        UserProfile(
          name: 'Comensal Custom',
          age: 28,
          gender: 'male',
          height: 175.0,
          weight: 75.0,
          activityLevel: 'moderate',
          bodyGoal: 'fat_loss',
          bmr: 1700.0,
          tdee: 2600.0,
          targetCalories: 1597.0,
          targetProtein: 140.0,
          targetCarbs: 155.0,
          targetFat: 45.0,
          updatedAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(createTestWidget());
      await pumpScreen(tester);

      // Verify custom target 1597 kcal is displayed and preserved
      expect(find.text('1597'), findsOneWidget);
    });
  });
}
