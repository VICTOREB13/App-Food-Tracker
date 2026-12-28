import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/diet_advisor_deterministic_builder.dart';
import 'package:food_tracker/core/services/ai/diet_advisor_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/dashboard/widgets/recommendations/ai_diet_pattern_sheet.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import '../../../support/fake_secure_storage.dart';

void main() {
  late Database db;
  late SecureStorageService storage;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 1, singleInstance: false, onCreate: (d, _) => DatabaseSchema.createAllTables(d)),
    );
    DatabaseService.instance.setDatabaseForTesting(db);
    storage = SecureStorageService.withStorage(FakeSecureStorage()..data['gemini_api_key'] = 'k');
    SecureStorageService.setMockInstance(storage);
  });

  tearDown(() async {
    AiResponseCache.instance.clear();
    SecureStorageService.resetInstance();
    await DatabaseService.instance.closeForTesting();
  });

  List<Meal> sampleMeals() {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - ((now.weekday - DateTime.monday) % 7));
    final saturday = DateTime(now.year, now.month, now.day - ((now.weekday - DateTime.saturday) % 7));
    return [
      Meal(id: '1', name: 'Arepa con queso', mealType: 'Desayuno', date: monday, calories: 420, protein: 16, carbs: 45, fat: 18, fiber: 3, sodium: 620, sugar: 2),
      Meal(id: '2', name: 'Pabellón', mealType: 'Almuerzo', date: monday, calories: 780, protein: 42, carbs: 70, fat: 32, fiber: 6, sodium: 1200, sugar: 8),
      Meal(id: '3', name: 'Hamburguesa', mealType: 'Cena', date: saturday, calories: 950, protein: 35, carbs: 65, fat: 54, fiber: 2, sodium: 1600, sugar: 44),
    ];
  }

  final profile = UserProfile(
    id: 'primary', age: 29, gender: 'male', height: 175, weight: 74,
    bmr: 1700, tdee: 2300, targetCalories: 2000, targetProtein: 140, targetCarbs: 200, targetFat: 60,
  );

  test('buildLocalInsight computes culprits, fiber deficit, sugar, weekday/weekend split, and local menu in 0 tokens', () {
    final sw = Stopwatch()..start();
    final es = DietAdvisorDeterministicBuilder.buildLocalInsight(
      meals: sampleMeals(), days: 7, profile: profile, language: 'es',
    );
    sw.stop();
    expect(sw.elapsedMilliseconds, lessThan(50));
    expect(es.fatInsight, contains('Hamburguesa'));
    expect(es.sodiumInsight, contains('Hamburguesa'));
    expect(es.fiberInsight, contains('meta 25g'));
    expect(es.fiberInsight, contains('Azúcar'));
    expect(es.generalSummary, contains('Entre semana'));
    expect(es.generalSummary, contains('fin de semana'));
    expect(es.visualHandMenu.first, contains('Arepa con queso'));
    expect(es.visualHandMenu[1], contains('Pabellón'));
    expect(es.suggestedSwaps.join(' '), contains('Hamburguesa'));

    final en = DietAdvisorDeterministicBuilder.buildLocalInsight(
      meals: sampleMeals(), days: 7, profile: profile, language: 'en',
    );
    expect(en.fatInsight, contains('Top source: Hamburguesa'));
    expect(en.generalSummary, contains('Weekdays'));
    expect(en.visualHandMenu.first, contains('Breakfast: Arepa con queso'));
  });

  test('getDietPatternInsights uses thinkingLevel OFF and maxOutputTokens 1024', () async {
    for (final m in sampleMeals()) {
      await DatabaseService.instance.upsertMeal(m);
    }
    Map<String, dynamic>? genConfig;
    final client = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      genConfig = body['generationConfig'] as Map<String, dynamic>;
      return http.Response(jsonEncode({
        'candidates': [
          {'content': {'parts': [{'text': jsonEncode({
            'days_analyzed': 7, 'fat_insight': 'AI fat', 'protein_insight': 'AI prot',
            'fiber_insight': 'AI fiber', 'sodium_insight': 'AI sod',
            'visual_hand_menu': ['Breakfast: Eggs'], 'suggested_swaps': ['Swap 1'], 'general_summary': 'AI summary',
          })}]}}
        ]
      }), 200);
    });
    final service = DietAdvisorService(dbService: DatabaseService.instance, storageService: storage, restClient: GeminiRestClient(client: client));
    final local = await service.getLocalDietPatternInsights(days: 7, language: 'en');
    expect(local.fatInsight, contains('Hamburguesa'));

    final ai = await service.getDietPatternInsights(days: 7, language: 'en');
    expect(ai.generalSummary, equals('AI summary'));
    expect(genConfig?['maxOutputTokens'], equals(1024));
    expect(genConfig?.containsKey('thinkingConfig'), isFalse);
  });

  testWidgets('AiDietPatternSheet renders local 0-token insight first and invokes LLM only on explicit tap', (tester) async {
    await tester.runAsync(() async {
      for (final m in sampleMeals()) {
        await DatabaseService.instance.upsertMeal(m);
      }
    });
    var httpCalls = 0;
    final client = MockClient((_) async {
      httpCalls++;
      return http.Response(jsonEncode({
        'candidates': [
          {'content': {'parts': [{'text': jsonEncode({
            'days_analyzed': 7, 'fat_insight': 'LLM Fat', 'protein_insight': 'OK',
            'fiber_insight': 'OK', 'sodium_insight': 'OK',
            'visual_hand_menu': ['Desayuno: Avena'], 'suggested_swaps': ['Swap'], 'general_summary': 'Síntesis LLM lista',
          })}]}}
        ]
      }), 200);
    });
    final service = DietAdvisorService(dbService: DatabaseService.instance, storageService: storage, restClient: GeminiRestClient(client: client));

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: AiDietPatternSheet(initialDays: 7, service: service)),
    ));
    await tester.pump();
    await tester.runAsync(() async => Future<void>.value());
    await tester.pumpAndSettle();

    expect(httpCalls, equals(0));
    expect(find.text('Local · 0 tokens'), findsOneWidget);
    expect(find.text('Síntesis personalizada'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('diet_advisor_llm_button')));
    await tester.tap(find.byKey(const Key('diet_advisor_llm_button')));
    await tester.pump();
    await tester.runAsync(() async => Future<void>.value());
    await tester.pumpAndSettle();

    expect(httpCalls, equals(1));
    expect(find.text('Síntesis LLM lista'), findsOneWidget);
  });
}
