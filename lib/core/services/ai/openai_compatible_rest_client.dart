import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:food_tracker/core/errors/gemini_api_exception.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';

/// Typed REST client for OpenAI-compatible providers (OpenRouter, OpenCode Go, OpenCode API).
class OpenAiCompatibleRestClient {
  final http.Client _client;
  final bool _ownsClient;
  final AiCacheTelemetry _telemetry;

  static http.Client _createDefaultClient() {
    final ioClient = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    return IOClient(ioClient);
  }

  OpenAiCompatibleRestClient({http.Client? client, AiCacheTelemetry? telemetry})
      : _client = client ?? _createDefaultClient(),
        _ownsClient = client == null,
        _telemetry = telemetry ?? AiCacheTelemetry.instance;

  /// Closes the underlying HTTP client if owned by this instance.
  void close() {
    if (_ownsClient) _client.close();
  }

  static final OpenAiCompatibleRestClient instance = OpenAiCompatibleRestClient();

  Map<String, String> _headers(AiInferenceProvider provider, {String? apiKey}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final trimmedKey = apiKey?.trim();
    if (trimmedKey != null && trimmedKey.isNotEmpty) {
      headers['Authorization'] = 'Bearer $trimmedKey';
    }
    headers.addAll(provider.extraHeaders);
    return headers;
  }

  /// Calls `POST chatCompletionsUrl` using Bearer auth and records prompt cache usage telemetry.
  Future<String> chatCompletions({
    required AiInferenceProvider provider,
    required String apiKey,
    required String model,
    required List<Map<String, dynamic>> messages,
    Map<String, dynamic>? responseFormat,
    double? temperature,
    int maxOutputTokens = 4096,
    String operation = 'chat_completions',
    Duration timeout = const Duration(seconds: 90),
  }) async {
    if (!provider.isOpenAiCompatible) {
      throw ArgumentError('OpenAiCompatibleRestClient does not handle ${provider.displayName}.');
    }
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw GeminiApiException(
        statusCode: 401,
        message: 'API key for ${provider.displayName} is empty.',
      );
    }

    final payload = <String, dynamic>{
      'model': model.trim(),
      'messages': messages,
      'max_tokens': maxOutputTokens,
      'response_format': responseFormat ?? const {'type': 'json_object'},
      if (temperature != null) 'temperature': temperature,
    };

    try {
      final response = await _client
          .post(
            Uri.parse(provider.chatCompletionsUrl),
            headers: _headers(provider, apiKey: trimmedKey),
            body: jsonEncode(payload),
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw GeminiApiException(
          statusCode: response.statusCode,
          message: '${provider.displayName} request failed (${response.statusCode}): ${response.body}',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const GeminiApiException(
          statusCode: 500,
          message: 'Invalid JSON map response payload.',
        );
      }
      if (decoded['error'] != null) {
        throw GeminiApiException(
          statusCode: response.statusCode,
          message: decoded['error'].toString(),
        );
      }

      final usage = _extractUsage(decoded, model: model.trim(), operation: operation);
      if (usage != null) _telemetry.recordRemoteUsage(usage);

      final text = _extractAssistantContent(decoded);
      _throwIfTerminalEmptyChoice(decoded, text);
      return text;
    } on GeminiApiException {
      rethrow;
    } on TimeoutException {
      rethrow;
    } on SocketException {
      rethrow;
    } on HttpException {
      rethrow;
    } on HandshakeException {
      rethrow;
    } catch (e) {
      throw GeminiApiException(statusCode: 500, message: e.toString());
    }
  }

  /// Queries `GET modelsUrl` and returns the raw list of model entries from `data`.
  Future<List<Map<String, dynamic>>> listModels({
    required AiInferenceProvider provider,
    String? apiKey,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (!provider.isOpenAiCompatible) {
      throw ArgumentError('OpenAiCompatibleRestClient does not handle ${provider.displayName}.');
    }

    try {
      final response = await _client
          .get(
            Uri.parse(provider.modelsUrl),
            headers: _headers(provider, apiKey: apiKey),
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw GeminiApiException(
          statusCode: response.statusCode,
          message: '${provider.displayName} models request failed (${response.statusCode}): ${response.body}',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const GeminiApiException(
          statusCode: 500,
          message: 'Invalid models JSON response payload.',
        );
      }
      final rawData = decoded['data'];
      if (rawData is! List) return const <Map<String, dynamic>>[];

      return rawData.whereType<Map<String, dynamic>>().toList();
    } on GeminiApiException {
      rethrow;
    } on TimeoutException {
      rethrow;
    } on SocketException {
      rethrow;
    } on HttpException {
      rethrow;
    } on HandshakeException {
      rethrow;
    } catch (e) {
      throw GeminiApiException(statusCode: 500, message: e.toString());
    }
  }

  static void _throwIfTerminalEmptyChoice(Map<String, dynamic> decoded, String text) {
    if (text.trim().isNotEmpty) return;
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return;
    final first = choices.first;
    if (first is! Map<String, dynamic>) return;
    final finishReason = first['finish_reason']?.toString().trim().toLowerCase();
    if (finishReason == 'length') {
      throw const GeminiApiException(
        statusCode: 422,
        message: 'MAX_TOKENS: output exhausted by token limit',
      );
    }
    if (finishReason == 'content_filter') {
      throw const GeminiApiException(
        statusCode: 422,
        message: 'SAFETY: content_filter',
      );
    }
  }

  static String _extractAssistantContent(Map<String, dynamic> decoded) {
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return '';
    final first = choices.first;
    if (first is! Map<String, dynamic>) return '';
    final message = first['message'];
    if (message is! Map<String, dynamic>) return '';
    final content = message['content'];
    if (content is String) return content;
    if (content is List) {
      final buffer = StringBuffer();
      for (final part in content) {
        if (part is Map<String, dynamic> && part['type'] == 'text' && part['text'] is String) {
          buffer.write(part['text']);
        }
      }
      return buffer.toString();
    }
    return '';
  }

  static AiUsageMetrics? _extractUsage(
    Map<String, dynamic> decoded, {
    required String model,
    required String operation,
  }) {
    final usage = decoded['usage'];
    if (usage is! Map<String, dynamic> || usage.isEmpty) return null;

    final promptTokens = _asInt(usage['prompt_tokens']);
    final completionTokens = _asInt(usage['completion_tokens']);
    final totalTokens = _asInt(usage['total_tokens']);
    final details = usage['prompt_tokens_details'];
    final cachedTokens = details is Map<String, dynamic> ? _asInt(details['cached_tokens']) : 0;

    return AiUsageMetrics(
      model: model,
      operation: operation,
      promptTokenCount: promptTokens,
      cachedContentTokenCount: cachedTokens,
      candidatesTokenCount: completionTokens,
      totalTokenCount: totalTokens > 0 ? totalTokens : promptTokens + completionTokens,
      localCacheHit: false,
      timestamp: DateTime.now(),
    );
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
