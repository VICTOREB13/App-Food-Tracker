import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/interfaces/diet_advisor_service_interface.dart';
import 'package:food_tracker/core/models/models.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

/// Clinical Diet Pattern Recommendation Engine powered by Gemini AI.
/// Analyzes longitudinal nutritional patterns (7, 14, 30 days) from SQLite and generates
/// actionable diagnostics, visual hand menus, and practical food swaps.
class DietAdvisorService implements IDietAdvisorService {
  final IDatabaseService _db;
  final SecureStorageService _storage;
  final GeminiRestClient _restClient;
  final OpenAiCompatibleRestClient _openAiRestClient;
  final AiResponseCache _responseCache;
  final AiCacheTelemetry _telemetry;

  static DietAdvisorService? _mockInstance;
  static final DietAdvisorService _defaultInstance = DietAdvisorService();
  static DietAdvisorService get instance => _mockInstance ?? _defaultInstance;

  @visibleForTesting
  static void setMockInstance(DietAdvisorService? mock) => _mockInstance = mock;

  static const String _systemPromptText =
      'Eres un nutricionista clínico experto en análisis de patrones alimentarios cotidianos. '
      'Responde únicamente en JSON válido acorde al esquema solicitado.';

  static const Map<String, dynamic> _systemInstruction = {
    'parts': [{
      'text': _systemPromptText,
    }],
  };

  static const Map<String, dynamic> _insightSchema = {
    'type': 'OBJECT',
    'required': [
      'days_analyzed', 'fat_insight', 'protein_insight', 'fiber_insight',
      'sodium_insight', 'visual_hand_menu', 'suggested_swaps', 'general_summary',
    ],
    'properties': {
      'days_analyzed': {'type': 'INTEGER'},
      'fat_insight': {'type': 'STRING'},
      'protein_insight': {'type': 'STRING'},
      'fiber_insight': {'type': 'STRING'},
      'sodium_insight': {'type': 'STRING'},
      'visual_hand_menu': {'type': 'ARRAY', 'items': {'type': 'STRING'}},
      'suggested_swaps': {'type': 'ARRAY', 'items': {'type': 'STRING'}},
      'general_summary': {'type': 'STRING'},
    },
  };

  DietAdvisorService({
    IDatabaseService? dbService, SecureStorageService? storageService, GeminiRestClient? restClient,
    OpenAiCompatibleRestClient? openAiRestClient,
    AiResponseCache? responseCache, AiCacheTelemetry? telemetry,
  })  : _db = dbService ?? DatabaseService.instance,
        _storage = storageService ?? SecureStorageService.instance,
        _restClient = restClient ?? GeminiRestClient.instance,
        _openAiRestClient = openAiRestClient ?? OpenAiCompatibleRestClient.instance,
        _responseCache = responseCache ?? AiResponseCache.instance,
        _telemetry = telemetry ?? AiCacheTelemetry.instance;

  @override
  Future<DietPatternInsight> getDietPatternInsights({int days = 7, bool forceRefresh = false}) async {
    try {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: days));
      final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      final meals = await _db.getMealsByRange(start, end);
      final profile = await _db.getUserProfile();
      if (meals.isEmpty) return DietPatternInsight.fallback(days: days);

      final provider = await _storage.getAiInferenceProvider();
      final apiKey = await _storage.getApiKeyForProvider(provider);
      if (apiKey == null || apiKey.trim().isEmpty) return DietPatternInsight.fallback(days: days);

      final savedModel = await _storage.getModelForProvider(provider);
      final model = (savedModel != null && savedModel.trim().isNotEmpty)
          ? savedModel.trim()
          : provider.defaultModel;
      final cacheKey = _buildFingerprint(
        provider: provider, days: days, model: model, profile: profile, meals: meals,
      );
      if (!forceRefresh) {
        final cached = _responseCache.get<DietPatternInsight>(cacheKey);
        if (cached != null) {
          _telemetry.recordLocalCacheHit(model: model, operation: 'diet_advisor');
          return cached;
        }
      }
      _telemetry.recordLocalCacheMiss();

      final summary = _computeMetricsSummary(meals, days, profile);
      final prompt = _buildAdvisorPrompt(summary, days, profile);
      final responseText = provider.isOpenAiCompatible
          ? await _openAiRestClient.chatCompletions(
              provider: provider,
              apiKey: apiKey.trim(),
              model: model,
              messages: [
                const {'role': 'system', 'content': _systemPromptText},
                {
                  'role': 'user',
                  'content': '$prompt\nDevuelve un objeto JSON con: days_analyzed (int), '
                      'fat_insight, protein_insight, fiber_insight, sodium_insight, '
                      'visual_hand_menu (array), suggested_swaps (array), general_summary.',
                },
              ],
              responseFormat: const {'type': 'json_object'},
              temperature: 0.4,
              maxOutputTokens: 4096,
              timeout: const Duration(seconds: 40),
              operation: '${provider.storageValue}_diet_advisor',
            )
          : await _restClient.generateContent(
              apiKey: apiKey.trim(), model: model, systemInstruction: _systemInstruction,
              contents: [{'role': 'user', 'parts': [{'text': prompt}]}],
              generationConfig: GeminiRestClient.buildGenerationConfig(
                model: model, thinkingLevel: 'LOW', temperature: 1.0, maxOutputTokens: 4096,
                responseMimeType: 'application/json', responseSchema: _insightSchema,
              ),
              timeout: const Duration(seconds: 40), operation: 'diet_advisor',
            );
      final insight = _parseInsightResponse(responseText, days);
      _responseCache.put<DietPatternInsight>(cacheKey, insight, ttl: AiResponseCache.dietAdvisorTtl);
      return insight;
    } catch (e) {
      debugPrint('DietAdvisorService: Error analyzing patterns ($e), using deterministic fallback');
      return DietPatternInsight.fallback(days: days);
    }
  }

  String _buildFingerprint({
    required AiInferenceProvider provider, required int days, required String model,
    required UserProfile? profile, required List<Meal> meals,
  }) {
    String latestMealIso = '';
    double totalCalories = 0.0;
    for (final meal in meals) {
      totalCalories += meal.calories;
      final iso = meal.date.toIso8601String();
      if (iso.compareTo(latestMealIso) > 0) latestMealIso = iso;
    }
    final canonical = [
      provider.storageValue, days, GeminiRestClient.normalizeModelId(model).toLowerCase(),
      (profile?.bodyGoal ?? '').trim().toLowerCase(), (profile?.targetCalories ?? 0.0).toStringAsFixed(0),
      meals.length, latestMealIso, totalCalories.round(),
    ].join('|');
    return 'diet_advisor:${sha256String(canonical)}';
  }

  String _computeMetricsSummary(List<Meal> meals, int days, UserProfile? profile) {
    double totalCal = 0, totalProt = 0, totalCarbs = 0, totalFat = 0;
    double totalFiber = 0, totalSodium = 0, totalSugar = 0;
    final dishFrequencies = <String, int>{};
    final loggedDates = <String>{};
    for (final m in meals) {
      loggedDates.add(m.date.toIso8601String().substring(0, 10));
      totalCal += m.calories;
      totalProt += m.protein;
      totalCarbs += m.carbs;
      totalFat += m.fat;
      totalFiber += m.fiber;
      totalSodium += m.sodium;
      totalSugar += m.sugar;
      dishFrequencies[m.name] = (dishFrequencies[m.name] ?? 0) + 1;
    }
    final divisor = loggedDates.isNotEmpty ? loggedDates.length : days;
    final topDishes = dishFrequencies.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final dishListStr = topDishes.take(5).map((e) => '${e.key} (${e.value}x)').join(', ');
    return '''
Días con registros: ${loggedDates.length} de $days días.
Promedios diarios:
- Calorías: ${(totalCal / divisor).toStringAsFixed(0)} kcal (Meta: ${profile?.targetCalories.toStringAsFixed(0) ?? 'N/A'})
- Proteínas: ${(totalProt / divisor).toStringAsFixed(1)} g (Meta: ${profile?.targetProtein.toStringAsFixed(0) ?? 'N/A'})
- Carbohidratos: ${(totalCarbs / divisor).toStringAsFixed(1)} g (Meta: ${profile?.targetCarbs.toStringAsFixed(0) ?? 'N/A'})
- Grasas: ${(totalFat / divisor).toStringAsFixed(1)} g (Meta: ${profile?.targetFat.toStringAsFixed(0) ?? 'N/A'})
- Fibra promedio: ${(totalFiber / divisor).toStringAsFixed(1)} g/día
- Sodio promedio: ${(totalSodium / divisor).toStringAsFixed(0)} mg/día
- Azúcar promedio: ${(totalSugar / divisor).toStringAsFixed(1)} g/día
Platos más frecuentes: $dishListStr.
''';
  }

  String _buildAdvisorPrompt(String metricsSummary, int days, UserProfile? profile) => '''
Analiza el historial nutricional del comensal de los últimos $days días:

$metricsSummary

Objetivo del comensal: ${profile?.bodyGoal ?? 'mantenimiento'}.
Genera diagnósticos de grasas, proteína, fibra y sodio, menú visual por mano (desayuno/almuerzo/cena), sustituciones prácticas locales y un resumen clínico conciso.
''';

  DietPatternInsight _parseInsightResponse(String responseText, int days) {
    try {
      var cleaned = responseText.trim();
      final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```').firstMatch(cleaned);
      if (fence != null) {
        cleaned = fence.group(1)!.trim();
      } else {
        final b1 = cleaned.indexOf('{');
        final b2 = cleaned.lastIndexOf('}');
        if (b1 != -1 && b2 > b1) cleaned = cleaned.substring(b1, b2 + 1).trim();
      }
      return DietPatternInsight.fromJson(jsonDecode(cleaned) as Map<String, dynamic>);
    } catch (_) {
      try {
        return DietPatternInsight.fromJson(jsonDecode(JsonRepairHelper.repair(responseText)) as Map<String, dynamic>);
      } catch (_) {
        return DietPatternInsight.fallback(days: days);
      }
    }
  }
}
