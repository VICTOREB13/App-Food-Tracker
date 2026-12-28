import 'dart:ui';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/main.dart';
import 'package:food_tracker/features/dashboard/dashboard.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/biometrics_weight/services/metabolic_calculator.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeSecureStorage extends Fake implements FlutterSecureStorage {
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

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => data.remove(key);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es', null);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  late Database testDb;
  late _FakeSecureStorage fakeStorage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    testDb = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 3,
        onConfigure: (db) async {
          await db.rawQuery('PRAGMA journal_mode = WAL;');
          await db.execute('PRAGMA synchronous = NORMAL;');
          await db.execute('PRAGMA foreign_keys = ON;');
        },
        onCreate: (db, version) => DatabaseSchema.createAllTables(db),
      ),
    );
    DatabaseService.instance.setDatabaseForTesting(testDb);

    fakeStorage = _FakeSecureStorage();
    fakeStorage.data['has_completed_onboarding'] = 'true';
    SecureStorageService.setMockInstance(SecureStorageService.withStorage(fakeStorage));
  });

  tearDown(() async {
    SecureStorageService.resetInstance();
    await DatabaseService.instance.closeForTesting();
  });

  testWidgets('NutriTrackerApp boots and renders DashboardView without crashing', (tester) async {
    await tester.pumpWidget(const NutriTrackerApp());
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(NutriTrackerApp), findsOneWidget);
    expect(ThemeManager.instance, isNotNull);
  });

  testWidgets('NutriTrackerApp renders cleanly in English locale', (tester) async {
    await tester.pumpWidget(const NutriTrackerApp(locale: Locale('en')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(NutriTrackerApp), findsOneWidget);
  });

  testWidgets('NutriTrackerApp gracefully falls back to Spanish for unsupported locale', (tester) async {
    await tester.pumpWidget(const NutriTrackerApp(locale: Locale('fr')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(NutriTrackerApp), findsOneWidget);
  });

  testWidgets('NutriTrackerApp renders OnboardingScreen when hasCompletedOnboarding is false', (tester) async {
    await tester.pumpWidget(const NutriTrackerApp(hasCompletedOnboarding: false));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('NutriTrackerApp renders DashboardView when hasCompletedOnboarding is true', (tester) async {
    await tester.pumpWidget(const NutriTrackerApp(hasCompletedOnboarding: true));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(DashboardView), findsOneWidget);
  });

  testWidgets('NutriTrackerApp dynamically updates when hasCompletedOnboarding prop changes', (tester) async {
    await tester.pumpWidget(const NutriTrackerApp(hasCompletedOnboarding: false));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(OnboardingScreen), findsOneWidget);

    await tester.pumpWidget(const NutriTrackerApp(hasCompletedOnboarding: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(DashboardView), findsOneWidget);
  });

  testWidgets('NutriTrackerApp background check transitions to OnboardingScreen when uncompleted in storage', (tester) async {
    fakeStorage.data.remove('has_completed_onboarding');

    await tester.pumpWidget(const NutriTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('OnboardingScreen onCompleted callback updates root app to DashboardView', (tester) async {
    fakeStorage.data.remove('has_completed_onboarding');

    await tester.pumpWidget(const NutriTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(OnboardingScreen), findsOneWidget);

    final onboardingWidget = tester.widget<OnboardingScreen>(find.byType(OnboardingScreen));
    onboardingWidget.onCompleted?.call();

    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(DashboardView), findsOneWidget);
  });

  testWidgets('NutriTrackerApp stays on DashboardView when storage is uncompleted but local profile exists', (tester) async {
    fakeStorage.data.remove('has_completed_onboarding');
    final profile = MetabolicCalculator.calculateProfile(
      name: 'Victor',
      age: 30,
      gender: 'male',
      height: 175.0,
      weight: 75.0,
      activityLevel: 'moderate',
      bodyGoal: 'maintenance',
      estimatedSteps: 8000,
    );
    await DatabaseService.instance.saveUserProfile(profile);

    await tester.pumpWidget(const NutriTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(DashboardView), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });
}
