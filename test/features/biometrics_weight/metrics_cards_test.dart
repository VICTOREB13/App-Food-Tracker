import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weekly_digest_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weight_history_bento_card.dart';
import 'package:food_tracker/features/dashboard/widgets/calories_hero_ring.dart';
import 'package:food_tracker/features/dashboard/widgets/macro_bento_card.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/master_prompt_bottom_sheet.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/metabolic_summary_bento_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../support/fake_secure_storage.dart';

Widget _wrapMetrics(Widget child) => MaterialApp(home: Scaffold(body: child));

Widget _wrapMetricsEs(Widget child) {
  return MaterialApp(
    locale: const Locale('es'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  group('WeeklyDigestCard Widget Tests', () {
    testWidgets('renders weekly stats and macro consistency bars', (tester) async {
      final now = DateTime.now();
      final meals = [
        Meal(name: 'Pollo', calories: 600, protein: 45, carbs: 50, fat: 15, date: now),
        Meal(
          name: 'Arroz',
          calories: 400,
          protein: 10,
          carbs: 70,
          fat: 5,
          date: now.subtract(const Duration(days: 1)),
        ),
      ];
      const goals = DailyGoals(calories: 2000, protein: 150, carbs: 200, fat: 60);

      await tester.pumpWidget(_wrapMetrics(WeeklyDigestCard(meals: meals, goals: goals)));

      expect(find.text('RESUMEN SEMANAL (7 DÍAS)'), findsOneWidget);
      expect(find.text('Promedio diario'), findsOneWidget);
      expect(find.text('Balance Neto Semanal'), findsOneWidget);
      expect(find.text('Proteína'), findsOneWidget);
      expect(find.text('Carbohidratos'), findsOneWidget);
      expect(find.text('Grasa'), findsOneWidget);
    });

    testWidgets('renders empty state on narrow 320dp viewport without overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const goals = DailyGoals(calories: 2000, protein: 150, carbs: 200, fat: 60);

      await tester.pumpWidget(
        _wrapMetrics(
          const SingleChildScrollView(
            child: WeeklyDigestCard(meals: [], goals: goals),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('RESUMEN SEMANAL (7 DÍAS)'), findsOneWidget);
      expect(find.text('0 / 7 días con registro'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('WeightHistoryBentoCard Widget Tests', () {
    setUpAll(() async {
      await initializeDateFormatting('es', null);
      await initializeDateFormatting('en', null);
    });

    testWidgets('muestra mensaje cuando no hay registros de peso', (tester) async {
      await tester.pumpWidget(_wrapMetrics(const WeightHistoryBentoCard(logs: [])));
      await tester.pumpAndSettle();

      expect(find.text('HISTORIAL DE PESO'), findsOneWidget);
      expect(find.text('0 registros'), findsOneWidget);
      expect(find.text('Sin registros de peso en este período.'), findsOneWidget);
    });

    testWidgets('muestra registros ordenados y notas asociadas', (tester) async {
      final now = DateTime(2026, 9, 8, 10, 0);
      final logs = [
        WeightLog(
          id: 'w1',
          date: now.subtract(const Duration(days: 1)),
          weight: 79.5,
          notes: 'En ayunas',
        ),
        WeightLog(id: 'w2', date: now, weight: 79.2, notes: 'Post-entreno'),
      ];

      await tester.pumpWidget(
        _wrapMetrics(SingleChildScrollView(child: WeightHistoryBentoCard(logs: logs))),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 registros'), findsOneWidget);
      expect(find.text('79.2'), findsOneWidget);
      expect(find.text('79.5'), findsOneWidget);
      expect(find.text('Post-entreno'), findsOneWidget);
      expect(find.text('En ayunas'), findsOneWidget);
    });

    testWidgets('soporta expansión y contracción cuando hay más de 4 registros', (tester) async {
      final baseDate = DateTime(2026, 9, 1);
      final logs = List.generate(
        6,
        (i) => WeightLog(
          id: 'w_$i',
          date: baseDate.add(Duration(days: i)),
          weight: 80.0 - (i * 0.2),
          notes: 'Día $i',
        ),
      );

      await tester.pumpWidget(
        _wrapMetrics(SingleChildScrollView(child: WeightHistoryBentoCard(logs: logs))),
      );
      await tester.pumpAndSettle();

      expect(find.text('6 registros'), findsOneWidget);
      expect(find.text('Ver todos (6)'), findsOneWidget);

      await tester.tap(find.text('Ver todos (6)'));
      await tester.pumpAndSettle();
      expect(find.text('Ver menos'), findsOneWidget);

      await tester.tap(find.text('Ver menos'));
      await tester.pumpAndSettle();
      expect(find.text('Ver todos (6)'), findsOneWidget);
    });

    testWidgets('formats dates according to active en vs es locale', (tester) async {
      final date = DateTime(2026, 9, 8, 10, 0);
      final logs = [WeightLog(id: 'w_loc', date: date, weight: 78.4)];
      final enExpected = DateFormat('EEE, d MMM yyyy', 'en').format(date);
      final esExpected = DateFormat('EEE, d MMM yyyy', 'es').format(date);
      expect(enExpected, isNot(equals(esExpected)));

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: WeightHistoryBentoCard(logs: logs)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(enExpected), findsOneWidget);
      expect(find.text(esExpected), findsNothing);

      await tester.pumpWidget(
        _wrapMetricsEs(WeightHistoryBentoCard(logs: logs)),
      );
      await tester.pumpAndSettle();
      expect(find.text(esExpected), findsOneWidget);
      expect(find.text(enExpected), findsNothing);
    });
  });

  group('MetabolicSummaryBentoCard UI Tests', () {
    final sampleProfile = UserProfile(
      id: 'test_user_bento',
      name: 'Victor',
      age: 28,
      gender: 'male',
      height: 178,
      weight: 78,
      bmr: 1750,
      tdee: 2500,
      targetCalories: 2000,
      targetProtein: 150,
      targetCarbs: 200,
      targetFat: 60,
      masterPrompt: 'Prompt de prueba bento',
      updatedAt: DateTime(2026, 10, 10),
    );

    testWidgets('renders explicit prompt action button and interactive trigger', (tester) async {
      await tester.pumpWidget(_wrapMetricsEs(MetabolicSummaryBentoCard(profile: sampleProfile)));
      await tester.pumpAndSettle();

      expect(find.text('RESUMEN METABÓLICO'), findsOneWidget);
      expect(find.text('2000'), findsOneWidget);
      expect(find.byKey(const Key('master_prompt_bento_trigger')), findsOneWidget);
      expect(find.byKey(const Key('master_prompt_open_sheet_button')), findsOneWidget);
      expect(find.byKey(const Key('master_prompt_quick_copy_button')), findsOneWidget);
      expect(find.text('Ver / Configurar'), findsOneWidget);
      expect(find.text('Toca para ver o personalizar el prompt'), findsOneWidget);

      await tester.tap(find.byKey(const Key('master_prompt_open_sheet_button')));
      await tester.pumpAndSettle();

      expect(find.byType(MasterPromptBottomSheet), findsOneWidget);
      expect(find.text('Prompt de prueba bento'), findsOneWidget);
    });

    testWidgets('Tapping Master Prompt banner trigger opens bottom sheet', (tester) async {
      await tester.pumpWidget(_wrapMetricsEs(MetabolicSummaryBentoCard(profile: sampleProfile)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('master_prompt_bento_trigger')));
      await tester.pumpAndSettle();

      expect(find.byType(MasterPromptBottomSheet), findsOneWidget);
    });

    testWidgets('Tapping quick copy button shows feedback snackbar', (tester) async {
      await tester.pumpWidget(_wrapMetricsEs(MetabolicSummaryBentoCard(profile: sampleProfile)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('master_prompt_quick_copy_button')));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('Saving edited prompt syncs SecureStorage, SQLite callback, and reopened sheet', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final rawStorage = FakeSecureStorage();
      final secure = SecureStorageService.withStorage(rawStorage);
      SecureStorageService.setMockInstance(secure);
      addTearDown(SecureStorageService.resetInstance);

      UserProfile? savedToDb;
      UserProfile? callbackProfile;
      await tester.pumpWidget(
        _wrapMetricsEs(
          MetabolicSummaryBentoCard(
            profile: sampleProfile,
            profileSaver: (p) async {
              savedToDb = p;
              return 1;
            },
            onProfileUpdated: (p) => callbackProfile = p,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('master_prompt_open_sheet_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editor de Prompt'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Prompt editado para SQLite');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar Prompt'));
      await tester.pumpAndSettle();

      expect(await secure.getMasterPrompt(), equals('Prompt editado para SQLite'));
      expect(savedToDb?.masterPrompt, equals('Prompt editado para SQLite'));
      expect(callbackProfile?.masterPrompt, equals('Prompt editado para SQLite'));
    });

    testWidgets('Shows error snackbar when SQLite profile save fails', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final secure = SecureStorageService.withStorage(FakeSecureStorage());
      SecureStorageService.setMockInstance(secure);
      addTearDown(SecureStorageService.resetInstance);

      await tester.pumpWidget(
        _wrapMetricsEs(
          MetabolicSummaryBentoCard(
            profile: sampleProfile,
            profileSaver: (_) async => throw Exception('DB locked'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('master_prompt_open_sheet_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editor de Prompt'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'No debe reportar éxito');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar Prompt'));
      await tester.pumpAndSettle();

      expect(find.text('No se pudo guardar el prompt en el perfil local.'), findsOneWidget);
    });
  });

  group('CaloriesHeroRing and MacroBentoCard Widget Tests', () {
    testWidgets('CaloriesHeroRing displays percentage and flame icon', (tester) async {
      await tester.pumpWidget(_wrapMetrics(const CaloriesHeroRing(current: 1500, goal: 2000)));

      expect(find.text('🔥'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('MacroBentoCard displays label, emoji, metrics and progress', (tester) async {
      await tester.pumpWidget(
        _wrapMetrics(
          const MacroBentoCard(
            label: 'Proteína',
            iconEmoji: '🍗',
            current: 120,
            goal: 150,
            color: Colors.red,
          ),
        ),
      );

      expect(find.text('Proteína'), findsOneWidget);
      expect(find.text('🍗'), findsOneWidget);
      expect(find.text('120/150g'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });
  });
}
