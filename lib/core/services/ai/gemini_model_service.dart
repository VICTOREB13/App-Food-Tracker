import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:food_tracker/core/errors/gemini_api_exception.dart';
import 'package:food_tracker/core/models/gemini_model_info.dart';
import 'package:food_tracker/core/services/ai/ai_persistent_cache.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_filter.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';

export 'package:food_tracker/core/errors/gemini_api_exception.dart';

class GeminiModelService {
  final http.Client _client;
  final bool _ownsClient;
  final AiPersistentCache _persistentCache;
  static const String _baseUrl = 'https://generativelanguage.googleapis.com/v1beta/models';

  GeminiModelService({http.Client? client, AiPersistentCache? persistentCache})
      : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _persistentCache = persistentCache ?? AiPersistentCache.instance;

  /// Closes the underlying HTTP client if owned by this instance.
  void close() {
    if (_ownsClient) _client.close();
  }

  static final GeminiModelService instance = GeminiModelService();

  /// Curated offline fallback models delegated to GeminiVisionFilter
  static const List<GeminiModelInfo> fallbackModels = GeminiVisionFilter.fallbackModels;

  /// Multimodal vision validation delegated to GeminiVisionFilter
  static bool isVisionCapableModel(Map<String, dynamic> model) =>
      GeminiVisionFilter.isVisionCapableModel(model);

  /// Default thinking budget token allocation for legacy reasoning models
  static const int defaultThinkingBudget = 1024;

  /// Default thinking level for Gemini 3.8 Flash and Pro clinical models
  static const String defaultThinkingLevel = 'MEDIUM';

  /// Sanitizes the model name by removing any 'models/' prefix.
  static String sanitizeModelName(String modelName) =>
      modelName.replaceFirst(RegExp(r'^models/'), '').trim();

  /// Normalizes model IDs to active API identifiers (e.g., gemini-3.1-pro -> gemini-3.1-pro-preview).
  static String normalizeModelId(String modelName) {
    final clean = sanitizeModelName(modelName);
    if (clean.toLowerCase() == 'gemini-3.1-pro') {
      return 'gemini-3.1-pro-preview';
    }
    return clean;
  }

  /// Determines whether a given Gemini model supports latent reasoning / clinical depth
  static bool supportsThinking(String modelName) {
    final lower = sanitizeModelName(modelName).toLowerCase();
    if (lower.contains('lite')) return false;
    return lower.startsWith('gemini-3') ||
        lower.startsWith('gemini-4') ||
        lower.contains('pro') ||
        lower.contains('thinking');
  }

  /// Resolves the thinking budget for a given model (null for Gemini 3, Gemini 4, Lite, and non-thinking models)
  static int? resolveThinkingBudget(String modelName) {
    final lower = sanitizeModelName(modelName).toLowerCase();
    if (lower.startsWith('gemini-3') || lower.startsWith('gemini-4') || lower.contains('lite')) return null;
    return supportsThinking(modelName) ? defaultThinkingBudget : null;
  }

  /// Resolves the thinking level for a given model ('MEDIUM' for Gemini 3.x / 4.x / Pro, null for Lite or non-thinking)
  static String? resolveThinkingLevel(String modelName) {
    final lower = sanitizeModelName(modelName).toLowerCase();
    if (lower.contains('lite')) return null;
    if (lower.startsWith('gemini-3') || lower.startsWith('gemini-4') || lower.contains('pro')) {
      return defaultThinkingLevel;
    }
    return null;
  }

  /// Builds a call configuration map with model and thinking level/budget when supported.
  /// Omits thinking_config and thinking levels strictly on Lite models to avoid HTTP 400 INVALID_ARGUMENT.
  static Map<String, dynamic> buildCallConfig({
    required String modelName,
    int? customThinkingBudget,
    String? customThinkingLevel,
  }) {
    final clean = normalizeModelId(modelName);
    final config = <String, dynamic>{'model': clean};
    final lower = clean.toLowerCase();
    if (lower.contains('lite')) {
      return config;
    }
    if (lower.startsWith('gemini-3') || lower.startsWith('gemini-4') || lower.contains('pro')) {
      final norm = customThinkingLevel?.toUpperCase().trim();
      if (norm == 'OFF') return config;
      var level = (norm == 'AUTO') ? 'MEDIUM' : (norm ?? resolveThinkingLevel(clean));
      if (level == 'XHIGH' && !lower.startsWith('gemini-4')) {
        level = 'HIGH';
      }
      if (level == 'MINIMAL' && (lower.contains('3.8') || lower.contains('pro'))) {
        level = 'LOW';
      }
      if (level != null) {
        config['thinking_level'] = level;
        config['thinking_config'] = {'thinking_level': level};
        config['thinkingConfig'] = {'thinkingLevel': level};
      }
      return config;
    }
    final budget = customThinkingBudget ?? resolveThinkingBudget(clean);
    if (budget != null) {
      config['thinking_budget'] = budget;
      config['thinking_config'] = {'thinking_budget': budget};
    }
    return config;
  }

  /// Queries Google Generative Language API (with 24h persistent `ai_cache`)
  /// and returns sorted, filtered vision models.
  Future<List<GeminiModelInfo>> fetchAvailableModels(
    String apiKey, {
    Duration timeout = const Duration(seconds: 10),
    bool forceRefresh = false,
  }) async {
    final sanitizedKey = apiKey.trim();
    if (sanitizedKey.isEmpty) {
      throw const GeminiApiException(
        statusCode: 400,
        message: 'La API Key de Gemini está vacía.',
      );
    }

    final keyHash = sha256String(sanitizedKey).substring(0, 12);
    final cacheKey = 'models_catalog:gemini:$keyHash';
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

    final uri = Uri.parse(_baseUrl).replace(queryParameters: {
      'pageSize': '100',
    });

    try {
      final response = await _client.get(
        uri,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'x-goog-api-key': sanitizedKey,
        },
      ).timeout(timeout);

      if (response.statusCode == 200) {
        final parsed = parseModelsResponse(response.body);
        if (parsed.isNotEmpty) {
          await _persistentCache.putJson(
            cacheKey: cacheKey,
            namespace: 'models_catalog',
            value: parsed.map((m) => m.toJson()).toList(),
            modelId: 'gemini_models_list',
            ttl: AiPersistentCache.modelsCatalogTtl,
          );
        }
        return parsed;
      }

      String errorMessage = 'Error al consultar modelos (${response.statusCode})';
      String? errorDetails;
      try {
        final Map<String, dynamic> errorJson = json.decode(response.body);
        if (errorJson['error'] is Map<String, dynamic>) {
          final err = errorJson['error'] as Map<String, dynamic>;
          errorDetails = err['message']?.toString();
        }
      } catch (_) {}

      switch (response.statusCode) {
        case 400:
          errorMessage = 'API Key de Gemini no válida o malformada.';
          break;
        case 403:
          errorMessage = 'Acceso denegado. Verifique permisos o cuota en Google AI Studio.';
          break;
        case 429:
          errorMessage = 'Cuota o límite de solicitudes excedido (HTTP 429).';
          break;
        case 500:
        case 503:
          errorMessage = 'Servicio de Google Gemini no disponible temporalmente.';
          break;
      }

      throw GeminiApiException(
        statusCode: response.statusCode,
        message: errorMessage,
        details: errorDetails,
      );
    } on SocketException catch (e) {
      throw GeminiApiException(
        statusCode: 0,
        message: 'Sin conexión a internet. Comprueba tu red.',
        details: e.message,
      );
    } on TimeoutException {
      throw const GeminiApiException(
        statusCode: 408,
        message: 'Tiempo de espera agotado al conectar con Google Gemini (10s).',
      );
    }
  }

  /// Parses raw JSON string into filtered and prioritized GeminiModelInfo list
  List<GeminiModelInfo> parseModelsResponse(String responseBody) {
    final Map<String, dynamic> data = json.decode(responseBody);
    final List<dynamic> rawList = (data['models'] as List<dynamic>?) ?? [];

    final List<GeminiModelInfo> filtered = [];

    for (final item in rawList) {
      if (item is! Map<String, dynamic>) continue;
      if (!GeminiVisionFilter.isVisionCapableModel(item)) continue;

      final rawName = (item['name'] ?? '').toString();
      final cleanName = rawName.startsWith('models/') ? rawName.substring(7) : rawName;

      final tier = GeminiVisionFilter.calculateTierRank(cleanName);
      final label = GeminiVisionFilter.calculateRecommendationLabel(cleanName);
      final isRecommended = tier <= 3 && !cleanName.contains('lite');

      filtered.add(GeminiModelInfo.fromGoogleJson(
        item,
        tierRank: tier,
        recommendationLabel: label,
        isRecommended: isRecommended,
      ));
    }

    filtered.sort((a, b) {
      final rankA = GeminiVisionFilter.calculateTierRank(a.name);
      final rankB = GeminiVisionFilter.calculateTierRank(b.name);
      if (rankA != rankB) return rankA.compareTo(rankB);
      return a.displayName.compareTo(b.displayName);
    });

    return filtered;
  }

  /// Resolves the effective model ID to use given the available models and stored preference
  static String resolveEffectiveModel({
    required List<GeminiModelInfo> availableModels,
    String? savedSelection,
  }) {
    if (savedSelection != null && savedSelection.trim().isNotEmpty) {
      final trimmed = savedSelection.trim();
      if (availableModels.any((m) => m.name == trimmed)) return trimmed;
      final normalized = normalizeModelId(trimmed);
      for (final m in availableModels) {
        if (normalizeModelId(m.name) == normalized) return m.name;
      }
    }

    final recommended = availableModels.firstWhere(
      (m) => m.isRecommended,
      orElse: () => availableModels.isNotEmpty
          ? availableModels.first
          : fallbackModels.first,
    );
    return recommended.name;
  }
}
