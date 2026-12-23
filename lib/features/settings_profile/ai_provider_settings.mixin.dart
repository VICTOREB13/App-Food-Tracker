import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_model_service.dart';
import 'settings_profile.model.dart';

/// Multi-provider BYOK state actions for [SettingsProfileController].
/// Manages active provider selection, per-provider encrypted keys/models,
/// and vision-capable model discovery for OpenAI-compatible services.
mixin AiProviderSettingsMixin on ChangeNotifier {
  SettingsProfileState get state;
  ISecureStoragePort get secureStoragePort;
  OpenAiCompatibleModelService get openAiModelService;
  void updateProviderState(SettingsProfileState next);
  Future<void> saveApiKey(String key);
  Future<void> saveSelectedGeminiModel(String modelName);

  AiInferenceProvider get activeProvider => state.activeAiProvider;
  bool get isLoadingProviderModels => state.isLoadingProviderModels;
  bool get isOnlineProviderModels => state.isOnlineProviderModels;

  String? apiKeyForProvider(AiInferenceProvider provider) =>
      provider == AiInferenceProvider.gemini ? state.geminiApiKey : state.providerApiKeys[provider];

  String selectedModelForProvider(AiInferenceProvider provider) {
    if (provider == AiInferenceProvider.gemini) {
      return state.selectedGeminiModel ?? AiInferenceProvider.gemini.defaultModel;
    }
    final saved = state.providerModels[provider];
    return (saved != null && saved.trim().isNotEmpty) ? saved : provider.defaultModel;
  }

  List<GeminiModelInfo> modelsForProvider(AiInferenceProvider provider) {
    if (provider == AiInferenceProvider.gemini) return state.availableGeminiModels;
    final cached = state.providerAvailableModels[provider];
    return (cached != null && cached.isNotEmpty)
        ? cached
        : OpenAiCompatibleModelService.fallbackModelsFor(provider);
  }

  Future<void> initProviderSettings() async {
    final active = await secureStoragePort.getAiInferenceProvider();
    final keys = <AiInferenceProvider, String>{};
    final models = <AiInferenceProvider, String>{};
    final catalogs = <AiInferenceProvider, List<GeminiModelInfo>>{};
    for (final p in AiInferenceProvider.values) {
      if (!p.isOpenAiCompatible) continue;
      final key = (await secureStoragePort.getApiKeyForProvider(p))?.trim();
      final model = (await secureStoragePort.getModelForProvider(p))?.trim();
      if (key != null && key.isNotEmpty) keys[p] = key;
      if (model != null && model.isNotEmpty) models[p] = model;
      catalogs[p] = OpenAiCompatibleModelService.fallbackModelsFor(p);
    }
    updateProviderState(state.copyWith(
      activeAiProvider: active,
      providerApiKeys: Map.unmodifiable(keys),
      providerModels: Map.unmodifiable(models),
      providerAvailableModels: Map.unmodifiable(catalogs),
      isOnlineProviderModels: false,
    ));
    if (active.isOpenAiCompatible) await loadProviderModels(active);
  }

  Future<void> selectAiProvider(AiInferenceProvider provider) async {
    await secureStoragePort.setAiInferenceProvider(provider);
    final keys = Map<AiInferenceProvider, String>.of(state.providerApiKeys);
    final models = Map<AiInferenceProvider, String>.of(state.providerModels);
    if (provider.isOpenAiCompatible) {
      final k = (await secureStoragePort.getApiKeyForProvider(provider))?.trim();
      final m = (await secureStoragePort.getModelForProvider(provider))?.trim();
      if (k != null && k.isNotEmpty) {
        keys[provider] = k;
      } else {
        keys.remove(provider);
      }
      if (m != null && m.isNotEmpty) {
        models[provider] = m;
      } else {
        models.remove(provider);
      }
    }
    updateProviderState(state.copyWith(
      activeAiProvider: provider,
      providerApiKeys: Map.unmodifiable(keys),
      providerModels: Map.unmodifiable(models),
      isOnlineProviderModels: false,
    ));
    if (provider.isOpenAiCompatible) await loadProviderModels(provider);
  }

  Future<void> saveProviderApiKey(AiInferenceProvider provider, String key) async {
    if (provider == AiInferenceProvider.gemini) return saveApiKey(key);
    final trimmed = key.trim();
    final keys = Map<AiInferenceProvider, String>.of(state.providerApiKeys);
    final catalogs = Map<AiInferenceProvider, List<GeminiModelInfo>>.of(state.providerAvailableModels);
    if (trimmed.isEmpty) {
      await secureStoragePort.deleteApiKeyForProvider(provider);
      keys.remove(provider);
      catalogs[provider] = OpenAiCompatibleModelService.fallbackModelsFor(provider);
      updateProviderState(state.copyWith(
        providerApiKeys: Map.unmodifiable(keys),
        providerAvailableModels: Map.unmodifiable(catalogs),
        isOnlineProviderModels: false,
      ));
      return;
    }
    await secureStoragePort.setApiKeyForProvider(provider, trimmed);
    keys[provider] = trimmed;
    updateProviderState(state.copyWith(providerApiKeys: Map.unmodifiable(keys)));
    await loadProviderModels(provider, forceRefresh: true);
  }

  Future<void> saveProviderModel(AiInferenceProvider provider, String model) async {
    if (provider == AiInferenceProvider.gemini) return saveSelectedGeminiModel(model);
    final trimmed = model.trim();
    final models = Map<AiInferenceProvider, String>.of(state.providerModels);
    if (trimmed.isEmpty) {
      await secureStoragePort.deleteModelForProvider(provider);
      models.remove(provider);
    } else {
      await secureStoragePort.setModelForProvider(provider, trimmed);
      models[provider] = trimmed;
    }
    updateProviderState(state.copyWith(providerModels: Map.unmodifiable(models)));
  }

  Future<void> loadProviderModels(
    AiInferenceProvider provider, {
    bool forceRefresh = false,
  }) async {
    if (!provider.isOpenAiCompatible) return;
    final fallback = OpenAiCompatibleModelService.fallbackModelsFor(provider);
    final apiKey = state.providerApiKeys[provider]?.trim();
    if (!forceRefresh && (apiKey == null || apiKey.isEmpty)) {
      final catalogs = Map<AiInferenceProvider, List<GeminiModelInfo>>.of(state.providerAvailableModels)
        ..[provider] = fallback;
      updateProviderState(state.copyWith(
        providerAvailableModels: Map.unmodifiable(catalogs),
        isLoadingProviderModels: false,
        isOnlineProviderModels: false,
      ));
      return;
    }
    updateProviderState(state.copyWith(isLoadingProviderModels: true));
    bool isOnline = false;
    List<GeminiModelInfo> effective = fallback;
    try {
      final fetched = await openAiModelService.fetchAvailableModels(provider: provider, apiKey: apiKey);
      if (fetched.isNotEmpty) {
        effective = fetched;
        isOnline = !identical(fetched, fallback);
      }
    } catch (_) {
      effective = fallback;
      isOnline = false;
    } finally {
      final nextCatalogs = Map<AiInferenceProvider, List<GeminiModelInfo>>.of(state.providerAvailableModels)
        ..[provider] = effective;
      updateProviderState(state.copyWith(
        providerAvailableModels: Map.unmodifiable(nextCatalogs),
        isLoadingProviderModels: false,
        isOnlineProviderModels: isOnline,
      ));
    }
  }
}
