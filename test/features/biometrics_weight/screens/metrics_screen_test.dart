import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/calorie_compliance_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/macro_distribution_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/quick_weight_entry_dialog.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/streak_compliance_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weight_history_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weight_trend_bento_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../../../support/fake_secure_storage.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await initializeDateFormatting('es', null);
  });

  late Database testDb;

  setUp(() async {
    testDb = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE weight_logs (
              id TEXT PRIMARY KEY,
              date TEXT NOT NULL,
              weight REAL NOT NULL,
              notes TEXT
            );
          ''');
          await db.execute('''
            CREATE TABLE meals (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              meal_type TEXT NOT NULL,
              date TEXT NOT NULL,
              image_path TEXT,
              calories REAL NOT NULL,
              protein REAL NOT NULL,
              carbs REAL NOT NULL,
              fat REAL NOT NULL,
              notes TEXT,
              ai_breakdown_json TEXT
            );
          ''');
        },
      ),
    );
    DatabaseService.instance.setDatabaseForTesting(testDb);

    // Seed sample weight logs
    final now = DateTime.now();
    await DatabaseService.instance.insertWeightLog(
      WeightLog(
        id: 'w1',
        weight: 80.0,
        date: now.subtract(const Duration(days: 15)),
      ),
    );
    await DatabaseService.instance.insertWeightLog(
      WeightLog(
        id: 'w2',
        weight: 78.5,
        date: now.subtract(const Duration(days: 2)),
      ),
    );

    // Seed sample meals
    await DatabaseService.instance.insertMeal(
      Meal(
        id: 'm1',
        name: 'Avena con Proteína',
        mealType: 'Desayuno',
        date: now.subtract(const Duration(days: 1)),
        calories: 450,
        protein: 35,
        carbs: 55,
        fat: 10,
      ),
    );
  });

  tearDown(() async {
    await DatabaseService.instance.closeForTesting();
  });

  group('MetricsScreen Widget Tests', () {
    testWidgets('renders all essential bento cards and controls', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: MetricsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Check App Bar
      expect(find.text('Métricas y Progreso'), findsOneWidget);
      expect(find.text('Analítica Local-First'), findsOneWidget);

      // Check Range Chips
      expect(find.text('7 días'), findsOneWidget);
      expect(find.text('30 días'), findsOneWidget);
      expect(find.text('90 días'), findsOneWidget);
      expect(find.text('Histórico'), findsOneWidget);

      // Check Bento Cards
      expect(find.byType(WeightTrendBentoCard), findsOneWidget);
      expect(find.byType(CalorieComplianceBentoCard), findsOneWidget);
      expect(find.byType(StreakComplianceBentoCard), findsOneWidget);
      expect(find.byType(MacroDistributionBentoCard), findsOneWidget);
      expect(find.byType(WeightHistoryBentoCard), findsOneWidget);

      // Check AppBar Record Weight action (no overlapping FAB)
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byKey(const ValueKey('record_weight_action_button')), findsOneWidget);
      expect(find.text('Registrar Peso'), findsWidgets);
    });

    testWidgets('range filter switches correctly between 7, 30 and 90 days', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MetricsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Default is 30 days
      expect(BiometricsWeightController.instance.selectedWeightDays, equals(30));

      // Switch to 7 days
      await tester.tap(find.text('7 días'));
      await tester.pumpAndSettle();
      expect(BiometricsWeightController.instance.selectedWeightDays, equals(7));

      // Switch to 90 days
      await tester.tap(find.text('90 días'));
      await tester.pumpAndSettle();
      expect(BiometricsWeightController.instance.selectedWeightDays, equals(90));

      // Switch to Histórico (0 days)
      await tester.tap(find.text('Histórico'));
      await tester.pumpAndSettle();
      expect(BiometricsWeightController.instance.selectedWeightDays, equals(0));
    });

    testWidgets('tapping AppBar Record Weight opens QuickWeightEntryDialog', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MetricsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('record_weight_action_button')));
      await tester.pumpAndSettle();

      expect(find.byType(QuickWeightEntryDialog), findsOneWidget);
      expect(find.text('PESO CORPORAL (KG)'), findsOneWidget);
    });

    test('computeRangeStart returns exactly N inclusive calendar days', () {
      final now = DateTime(2026, 12, 29, 23, 59);
      final start30 = MetricsScreen.computeRangeStart(now, 30);
      final today = DateTime(now.year, now.month, now.day);
      final inclusiveDays = today.difference(start30).inDays + 1;
      expect(inclusiveDays, equals(30));
      expect(MetricsScreen.computeRangeStart(now, 0), equals(DateTime(2000, 1, 1)));
    });

    testWidgets('30-day window logs at most 30 days and loads real DailyGoals from storage', (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        SecureStorageService.resetInstance();
      });

      SharedPreferences.setMockInitialValues({});
      final fakeStorage = FakeSecureStorage();
      final secure = SecureStorageService.withStorage(fakeStorage);
      await secure.setDailyGoals(
        const DailyGoals(calories: 1573, protein: 140, carbs: 160, fat: 45),
      );
      SecureStorageService.setMockInstance(secure);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day, 12);
      for (var i = 0; i < 31; i++) {
        await DatabaseService.instance.insertMeal(
          Meal(
            id: 'day_$i',
            name: 'Meal $i',
            mealType: 'Almuerzo',
            date: today.subtract(Duration(days: i)),
            calories: 1500,
            protein: 120,
            carbs: 150,
            fat: 45,
          ),
        );
      }

      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MetricsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // 30 distinct calendar days (not 31) and real 1573 kcal goal (not 2000)
      expect(find.textContaining('31 / 30'), findsNothing);
      expect(find.textContaining('31 of 30'), findsNothing);
      expect(find.text('30 of 30 days with intake'), findsOneWidget);
      expect(find.text('30 of 30 days logged (100%)'), findsOneWidget);
      expect(find.textContaining('1573 kcal'), findsWidgets);
      expect(find.textContaining('2000 kcal'), findsNothing);
    });
  });
}
