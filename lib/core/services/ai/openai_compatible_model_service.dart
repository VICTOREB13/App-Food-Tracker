import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/models/gemini_model_info.dart';
import 'package:food_tracker/core/services/ai/ai_persistent_cache.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';

/// Lists and filters vision-capable models for OpenAI-compatible BYOK providers,
/// reusing [GeminiModelInfo] so the Settings model picker works uniformly across providers.
class OpenAiCompatibleModelService {
  final OpenAiCompatibleRestClient _restClient;
  final AiPersistentCache _persistentCache;

  OpenAiCompatibleModelService({
    OpenAiCompatibleRestClient? restClient,
    AiPersistentCache? persistentCache,
  })  : _restClient = restClient ?? OpenAiCompatibleRestClient.instance,
        _persistentCache = persistentCache ?? AiPersistentCache.instance;

  static final OpenAiCompatibleModelService instance = OpenAiCompatibleModelService();

  static const List<GeminiModelInfo> _openRouterFallback = [
    GeminiModelInfo(
      name: 'google/gemini-2.5-flash',
      displayName: 'Gemini 2.5 Flash (OpenRouter)',
      description: 'Modelo multimodal rápido y económico.',
      isRecommended: true,
      recommendationLabel: 'Fast',
      inputTokenLimit: 1048576,
      outputTokenLimit: 8192,
    ),
    GeminiModelInfo(
      name: 'openai/gpt-4o-mini',
      displayName: 'GPT-4o Mini (OpenRouter)',
      description: 'Buen balance entre costo, velocidad y visión.',
      isRecommended: true,
      recommendationLabel: 'Fast',
      inputTokenLimit: 128000,
      outputTokenLimit: 4096,
    ),
    GeminiModelInfo(
      name: 'anthropic/claude-3.5-sonnet',
      displayName: 'Claude 3.5 Sonnet (OpenRouter)',
      description: 'Alta precisión para platos complejos.',
      isRecommended: true,
      recommendationLabel: 'Think',
      inputTokenLimit: 200000,
      outputTokenLimit: 8192,
    ),
    GeminiModelInfo(
      name: 'google/gemini-2.5-pro',
      displayName: 'Gemini 2.5 Pro (OpenRouter)',
      description: 'Razonamiento visual detallado para comidas densas.',
      isRecommended: false,
      recommendationLabel: 'Think',
      inputTokenLimit: 1048576,
      outputTokenLimit: 8192,
    ),
  ];

  static const List<GeminiModelInfo> _openCodeFallback = [
    GeminiModelInfo(
      name: 'gpt-4o-mini',
      displayName: 'GPT-4o Mini',
      description: 'Modelo multimodal rápido por defecto.',
      isRecommended: true,
      recommendationLabel: 'Fast',
      inputTokenLimit: 128000,
      outputTokenLimit: 4096,
    ),
    GeminiModelInfo(
      name: 'gpt-4o',
      displayName: 'GPT-4o',
      description: 'Alta precisión visual para análisis detallado.',
      isRecommended: true,
      recommendationLabel: 'Think',
      inputTokenLimit: 128000,
      outputTokenLimit: 4096,
    ),
    GeminiModelInfo(
      name: 'claude-sonnet-4',
      displayName: 'Claude Sonnet 4',
      description: 'Buen desempeño en descomposición de platos.',
      isRecommended: false,
      recommendationLabel: 'Think',
      inputTokenLimit: 200000,
      outputTokenLimit: 8192,
    ),
  ];

  /// Returns curated offline fallback models for the given provider.
  static List<GeminiModelInfo> fallbackModelsFor(AiInferenceProvider provider) => switch (provider) {
        AiInferenceProvider.openRouter => _openRouterFallback,
        AiInferenceProvider.openCodeGo => _openCodeFallback,
        AiInferenceProvider.openCodeApi => _openCodeFallback,
        AiInferenceProvider.gemini => const <GeminiModelInfo>[],
      };

  /// Returns true when the model accepts image inputs (or omits modality metadata).
  static bool isVisionCapable(Map<String, dynamic> rawModel) {
    final architecture = rawModel['architecture'];
    final archModalities = architecture is Map<String, dynamic> ? architecture['input_modalities'] : null;
    final modalities = archModalities is List ? archModalities : rawModel['input_modalities'];
    if (modalities is List && modalities.isNotEmpty) {
      return modalities.any((m) => m.toString().toLowerCase() == 'image');
    }
    return true;
  }

  /// Fetches live models from `provider.modelsUrl` (with 24h persistent `ai_cache`),
  /// filters by vision support, sorts curated entries first, and falls back gracefully.
  Future<List<GeminiModelInfo>> fetchAvailableModels({
    required AiInferenceProvider provider,
    String? apiKey,
    Duration timeout = const Duration(seconds: 15),
    bool forceRefresh = false,
  }) async {
    if (!provider.isOpenAiCompatible) return const <GeminiModelInfo>[];
    final fallback = fallbackModelsFor(provider);
    final curatedById = {for (final m in fallback) m.name.toLowerCase(): m};
    final keyScope = (apiKey != null && apiKey.trim().isNotEmpty)
        ? sha256String(apiKey.trim()).substring(0, 12)
        : 'anon';
    final cacheKey = 'models_catalog:${provider.storageValue}:$keyScope';
    if (!forceRefresh) {
      final cached = await _persistentCache.getJson(cacheKey);
      if (cached is List && cached.isNotEmpty) {
        final list = cached
            .whereType<Map<String, dynamic>>()
            .map(GeminiModelInfo.fromJson)
            .toList();
        if (list.isNotEmpty) return list;
      }
    }

    try {
      final rawModels = await _restClient.listModels(
        provider: provider,
        apiKey: apiKey,
        timeout: timeout,
      );

      final parsed = <GeminiModelInfo>[];
      for (final item in rawModels) {
        final id = (item['id'] ?? '').toString().trim();
        if (id.isEmpty || !isVisionCapable(item)) continue;

        final curated = curatedById[id.toLowerCase()];
        final rawName = (item['name'] ?? curated?.displayName ?? id).toString().trim();
        final description = (item['description'] ?? curated?.description ?? '').toString().trim();
        final contextLen = (item['context_length'] as num?)?.toInt() ?? curated?.inputTokenLimit ?? 0;

        parsed.add(
          GeminiModelInfo(
            name: id,
            displayName: rawName.isNotEmpty ? rawName : id,
            description: description,
            isRecommended: curated?.isRecommended ?? false,
            recommendationLabel: curated?.recommendationLabel,
            inputTokenLimit: contextLen,
            outputTokenLimit: curated?.outputTokenLimit ?? 0,
            supportedGenerationMethods: const ['chat/completions'],
            inputModalities: const ['TEXT', 'IMAGE'],
          ),
        );
      }

      if (parsed.isEmpty) return fallback;

      parsed.sort((a, b) {
        final aCurated = curatedById.containsKey(a.name.toLowerCase());
        final bCurated = curatedById.containsKey(b.name.toLowerCase());
        if (aCurated != bCurated) return aCurated ? -1 : 1;
        if (a.isRecommended != b.isRecommended) return a.isRecommended ? -1 : 1;
        return a.displayName.compareTo(b.displayName);
      });

      await _persistentCache.putJson(
        cacheKey: cacheKey,
        namespace: 'models_catalog',
        value: parsed.map((m) => m.toJson()).toList(),
        modelId: '${provider.storageValue}_models_list',
        ttl: AiPersistentCache.modelsCatalogTtl,
      );
      return parsed;
    } catch (_) {
      return fallback;
    }
  }
}
