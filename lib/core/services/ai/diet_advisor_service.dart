import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/interfaces/diet_advisor_service_interface.dart';
import 'package:food_tracker/core/models/models.dart';
import 'package:food_tracker/core/ports/database_port.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/diet_advisor_deterministic_builder.dart';
import 'package:food_tracker/core/services/ai/diet_advisor_prompt_builder.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/core/services/platform/locale_provider.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

/// Clinical Diet Pattern Recommendation Engine powered by Gemini / OpenAI-compatible AI.
/// Analyzes longitudinal nutritional patterns (7, 14, 30 days) from SQLite with personalized
/// `masterPrompt` goals and ES/EN parity, keeping coaching bias out of meal vision.
class DietAdvisorService implements IDietAdvisorService {
  final IDatabasePort _db;
  final SecureStorageService _storage;
  final GeminiRestClient _restClient;
  final OpenAiCompatibleRestClient _openAiRestClient;
  final AiResponseCache _responseCache;
  final AiCacheTelemetry _telemetry;
  final LocaleProvider? _localeProvider;

  static LocaleProvider? _defaultLocaleProvider;
  static DietAdvisorService? _mockInstance;
  static final DietAdvisorService _defaultInstance = DietAdvisorService();
  static DietAdvisorService get instance => _mockInstance ?? _defaultInstance;

  /// Configures the default app locale callback from the composition root.
  static void configureLocaleProvider(LocaleProvider? provider) =>
      _defaultLocaleProvider = provider;

  @visibleForTesting
  static void setMockInstance(DietAdvisorService? mock) => _mockInstance = mock;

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
    IDatabasePort? dbService,
    SecureStorageService? storageService,
    GeminiRestClient? restClient,
    OpenAiCompatibleRestClient? openAiRestClient,
    AiResponseCache? responseCache,
    AiCacheTelemetry? telemetry,
    LocaleProvider? localeProvider,
  })  : _db = dbService ?? DatabaseService.instance,
        _storage = storageService ?? SecureStorageService.instance,
        _restClient = restClient ?? GeminiRestClient.instance,
        _openAiRestClient = openAiRestClient ?? OpenAiCompatibleRestClient.instance,
        _responseCache = responseCache ?? AiResponseCache.instance,
        _telemetry = telemetry ?? AiCacheTelemetry.instance,
        _localeProvider = localeProvider;

  String _resolveLanguage(String? explicit) {
    if (explicit != null && explicit.trim().isNotEmpty) {
      return explicit.trim().toLowerCase().startsWith('en') ? 'en' : 'es';
    }
    try {
      final code = (_localeProvider ?? _defaultLocaleProvider)?.call()?.languageCode;
      if (code != null && code.trim().isNotEmpty) {
        return code.trim().toLowerCase().startsWith('en') ? 'en' : 'es';
      }
    } catch (_) {}
    return 'es';
  }

  static const int synthesisMaxOutputTokens = 1024;
  static const String synthesisThinkingLevel = 'OFF';

  /// Deterministic local insight computed in `<10 ms` with `0` API tokens.
  Future<DietPatternInsight> getLocalDietPatternInsights({
    int days = 7,
    String? language,
  }) async {
    final effectiveLanguage = _resolveLanguage(language);
    try {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day - days);
      final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      final meals = await _db.getMealsByRange(start, end);
      final profile = await _db.getUserProfile();
      return DietAdvisorDeterministicBuilder.buildLocalInsight(
        meals: meals,
        days: days,
        profile: profile,
        language: effectiveLanguage,
      );
    } catch (e) {
      debugPrint('DietAdvisorService: Local insight error ($e), returning default fallback');
      return DietPatternInsight.fallback(days: days, language: effectiveLanguage);
    }
  }

  @override
  Future<DietPatternInsight> getDietPatternInsights({
    int days = 7,
    bool forceRefresh = false,
    String? language,
  }) async {
    final effectiveLanguage = _resolveLanguage(language);
    List<Meal> meals = const [];
    UserProfile? profile;
    try {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day - days);
      final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      meals = await _db.getMealsByRange(start, end);
      profile = await _db.getUserProfile();
      if (meals.isEmpty) {
        return DietPatternInsight.fallback(days: days, language: effectiveLanguage);
      }

      final provider = await _storage.getAiInferenceProvider();
      final apiKey = await _storage.getApiKeyForProvider(provider);
      if (apiKey == null || apiKey.trim().isEmpty) {
        return DietAdvisorDeterministicBuilder.buildLocalInsight(
          meals: meals,
          days: days,
          profile: profile,
          language: effectiveLanguage,
        );
      }

      final savedModel = await _storage.getModelForProvider(provider);
      final model = (savedModel != null && savedModel.trim().isNotEmpty)
          ? savedModel.trim()
          : provider.defaultModel;

      final storedMasterPrompt = await _storage.getMasterPrompt();
      final effectiveMasterPrompt = (storedMasterPrompt != null && storedMasterPrompt.trim().isNotEmpty)
          ? storedMasterPrompt.trim()
          : (profile?.masterPrompt?.trim().isNotEmpty == true ? profile!.masterPrompt!.trim() : null);

      final cacheKey = _buildFingerprint(
        provider: provider,
        days: days,
        language: effectiveLanguage,
        model: model,
        profile: profile,
        masterPrompt: effectiveMasterPrompt,
        meals: meals,
      );
      if (!forceRefresh) {
        final cached = _responseCache.get<DietPatternInsight>(cacheKey);
        if (cached != null) {
          _telemetry.recordLocalCacheHit(model: model, operation: 'diet_advisor');
          return cached;
        }
      }
      _telemetry.recordLocalCacheMiss();

      final systemPromptText = DietAdvisorPromptBuilder.systemPrompt(effectiveLanguage);
      final summary = DietAdvisorPromptBuilder.computeMetricsSummary(
        meals,
        days,
        profile,
        language: effectiveLanguage,
      );
      final prompt = DietAdvisorPromptBuilder.buildAdvisorPrompt(
        metricsSummary: summary,
        days: days,
        profile: profile,
        masterPrompt: effectiveMasterPrompt,
        language: effectiveLanguage,
      );

      final responseText = provider.isOpenAiCompatible
          ? await _openAiRestClient.chatCompletions(
              provider: provider,
              apiKey: apiKey.trim(),
              model: model,
              messages: [
                {'role': 'system', 'content': systemPromptText},
                {
                  'role': 'user',
                  'content': '$prompt\n${DietAdvisorPromptBuilder.openAiJsonReminder(effectiveLanguage)}',
                },
              ],
              responseFormat: const {'type': 'json_object'},
              temperature: 0.4,
              maxOutputTokens: synthesisMaxOutputTokens,
              timeout: const Duration(seconds: 40),
              operation: '${provider.storageValue}_diet_advisor',
            )
          : await _restClient.generateContent(
              apiKey: apiKey.trim(),
              model: model,
              systemInstruction: {'parts': [{'text': systemPromptText}]},
              contents: [{'role': 'user', 'parts': [{'text': prompt}]}],
              generationConfig: GeminiRestClient.buildGenerationConfig(
                model: model,
                thinkingLevel: synthesisThinkingLevel,
                temperature: 1.0,
                maxOutputTokens: synthesisMaxOutputTokens,
                responseMimeType: 'application/json',
                responseSchema: _insightSchema,
              ),
              timeout: const Duration(seconds: 40),
              operation: 'diet_advisor',
            );
      final insight = _parseInsightResponse(responseText, days, effectiveLanguage);
      _responseCache.put<DietPatternInsight>(cacheKey, insight, ttl: AiResponseCache.dietAdvisorTtl);
      return insight;
    } catch (e) {
      debugPrint('DietAdvisorService: Error analyzing patterns ($e), using deterministic insight');
      return DietAdvisorDeterministicBuilder.buildLocalInsight(
        meals: meals,
        days: days,
        profile: profile,
        language: effectiveLanguage,
      );
    }
  }

  String _buildFingerprint({
    required AiInferenceProvider provider,
    required int days,
    required String language,
    required String model,
    required UserProfile? profile,
    required String? masterPrompt,
    required List<Meal> meals,
  }) {
    String latestMealIso = '';
    double totalCal = 0, totalProt = 0, totalFat = 0, totalFiber = 0, totalSodium = 0;
    for (final meal in meals) {
      totalCal += meal.calories;
      totalProt += meal.protein;
      totalFat += meal.fat;
      totalFiber += meal.fiber;
      totalSodium += meal.sodium;
      final iso = meal.date.toIso8601String();
      if (iso.compareTo(latestMealIso) > 0) latestMealIso = iso;
    }
    final normalizedMaster = (masterPrompt ?? '').replaceAll('\r\n', '\n').trim();
    final masterHash = normalizedMaster.isEmpty ? '' : sha256String(normalizedMaster);
    final canonical = [
      provider.storageValue,
      days,
      language,
      GeminiRestClient.normalizeModelId(model).toLowerCase(),
      (profile?.bodyGoal ?? '').trim().toLowerCase(),
      (profile?.targetCalories ?? 0.0).toStringAsFixed(0),
      masterHash,
      meals.length,
      latestMealIso,
      totalCal.round(),
      totalProt.round(),
      totalFat.round(),
      totalFiber.round(),
      totalSodium.round(),
    ].join('|');
    return 'diet_advisor:${sha256String(canonical)}';
  }

  DietPatternInsight _parseInsightResponse(String responseText, int days, String language) {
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
        return DietPatternInsight.fallback(days: days, language: language);
      }
    }
  }
}
