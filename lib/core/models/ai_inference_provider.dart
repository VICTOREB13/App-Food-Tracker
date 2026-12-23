/// Supported BYOK AI inference providers for multimodal meal analysis and coaching.
enum AiInferenceProvider {
  gemini(
    storageValue: 'gemini',
    displayName: 'Google Gemini',
    chatCompletionsUrl: 'https://generativelanguage.googleapis.com/v1beta',
    modelsUrl: 'https://generativelanguage.googleapis.com/v1beta/models',
    defaultModel: 'gemini-3.8-flash',
    supportsDecisionGate: true,
    supportsThinkingConfig: true,
    apiKeyStorageKey: 'gemini_api_key',
    modelStorageKey: 'gemini_selected_model',
  ),
  openRouter(
    storageValue: 'openrouter',
    displayName: 'OpenRouter',
    chatCompletionsUrl: 'https://openrouter.ai/api/v1/chat/completions',
    modelsUrl: 'https://openrouter.ai/api/v1/models',
    defaultModel: 'google/gemini-2.5-flash',
    supportsDecisionGate: false,
    supportsThinkingConfig: false,
    apiKeyStorageKey: 'openrouter_api_key',
    modelStorageKey: 'openrouter_selected_model',
  ),
  openCodeGo(
    storageValue: 'opencode_go',
    displayName: 'OpenCode Go',
    chatCompletionsUrl: 'https://opencode.ai/inference/go/openai/v1/chat/completions',
    modelsUrl: 'https://opencode.ai/inference/go/v1/models',
    defaultModel: 'gpt-4o-mini',
    supportsDecisionGate: false,
    supportsThinkingConfig: false,
    apiKeyStorageKey: 'opencode_go_api_key',
    modelStorageKey: 'opencode_go_selected_model',
  ),
  openCodeApi(
    storageValue: 'opencode_api',
    displayName: 'OpenCode API',
    chatCompletionsUrl: 'https://opencode.ai/inference/openai/v1/chat/completions',
    modelsUrl: 'https://opencode.ai/inference/v1/models',
    defaultModel: 'gpt-4o-mini',
    supportsDecisionGate: false,
    supportsThinkingConfig: false,
    apiKeyStorageKey: 'opencode_api_key',
    modelStorageKey: 'opencode_api_selected_model',
  );

  final String storageValue;
  final String displayName;
  final String chatCompletionsUrl;
  final String modelsUrl;
  final String defaultModel;
  final bool supportsDecisionGate;
  final bool supportsThinkingConfig;
  final String apiKeyStorageKey;
  final String modelStorageKey;

  const AiInferenceProvider({
    required this.storageValue,
    required this.displayName,
    required this.chatCompletionsUrl,
    required this.modelsUrl,
    required this.defaultModel,
    required this.supportsDecisionGate,
    required this.supportsThinkingConfig,
    required this.apiKeyStorageKey,
    required this.modelStorageKey,
  });

  /// Returns true when the provider speaks the OpenAI-compatible Chat Completions API.
  bool get isOpenAiCompatible => this != AiInferenceProvider.gemini;

  /// Provider-specific extra HTTP headers required on inference requests.
  Map<String, String> get extraHeaders => switch (this) {
        AiInferenceProvider.openRouter => const {
            'HTTP-Referer': 'https://github.com/VICTOREB13/App-Food-Tracker',
            'X-OpenRouter-Title': 'Food Tracker',
          },
        _ => const <String, String>{},
      };

  /// Parses a stored provider identifier case-insensitively, defaulting to [gemini].
  static AiInferenceProvider fromString(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final provider in AiInferenceProvider.values) {
      if (provider.storageValue == normalized) return provider;
    }
    return AiInferenceProvider.gemini;
  }
}
