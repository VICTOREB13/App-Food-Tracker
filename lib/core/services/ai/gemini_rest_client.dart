import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:food_tracker/core/errors/gemini_api_exception.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/gemini_payload_codec.dart';

/// Typed HTTP REST Client for Google Generative Language API (v1beta).
/// Handles SSE streaming, unary generation, decisions gate, and context caching.
class GeminiRestClient {
  final http.Client _client;
  final bool _ownsClient;
  final AiCacheTelemetry _telemetry;
  static const String baseUrl = 'https://generativelanguage.googleapis.com/v1beta';

  static http.Client _createDefaultClient() {
    final ioClient = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    return IOClient(ioClient);
  }

  GeminiRestClient({http.Client? client, AiCacheTelemetry? telemetry})
      : _client = client ?? _createDefaultClient(),
        _ownsClient = client == null,
        _telemetry = telemetry ?? AiCacheTelemetry.instance;

  /// Closes the underlying HTTP client if owned by this instance.
  void close() {
    if (_ownsClient) _client.close();
  }

  static final GeminiRestClient instance = GeminiRestClient();

  Map<String, String> _headers(String apiKey) => {
        'Content-Type': 'application/json',
        'x-goog-api-key': apiKey.trim(),
      };

  static const Set<String> validThinkingLevels = GeminiPayloadCodec.validThinkingLevels;
  static String normalizeModelId(String model) => GeminiPayloadCodec.normalizeModelId(model);
  static String? resolveEffectiveThinkingLevel(String model, String? thinkingLevel) =>
      GeminiPayloadCodec.resolveEffectiveThinkingLevel(model, thinkingLevel);
  static Map<String, dynamic> buildGenerationConfig({
    required String model, String? thinkingLevel, double temperature = 1.0,
    int maxOutputTokens = 16384, String responseMimeType = 'application/json',
    Map<String, dynamic>? responseSchema, String? mediaResolution,
  }) => GeminiPayloadCodec.buildGenerationConfig(
    model: model, thinkingLevel: thinkingLevel, temperature: temperature,
    maxOutputTokens: maxOutputTokens, responseMimeType: responseMimeType,
    responseSchema: responseSchema, mediaResolution: mediaResolution,
  );

  Map<String, dynamic> _buildGeneratePayload({
    required String cleanModel, required List<Map<String, dynamic>> contents,
    Map<String, dynamic>? systemInstruction, Map<String, dynamic>? generationConfig,
    String? cachedContent, String? thinkingLevel, int maxOutputTokens = 16384,
  }) => {
        'contents': contents,
        'generationConfig': generationConfig ??
            buildGenerationConfig(model: cleanModel, thinkingLevel: thinkingLevel, maxOutputTokens: maxOutputTokens),
        if (systemInstruction != null) 'systemInstruction': systemInstruction,
        if (cachedContent != null && cachedContent.isNotEmpty) 'cachedContent': cachedContent,
      };

  Map<String, dynamic> _decodeJsonOrThrow(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        if (decoded.containsKey('error')) {
          throw GeminiApiException(statusCode: response.statusCode, message: decoded['error'].toString());
        }
        return decoded;
      }
      throw const GeminiApiException(statusCode: 500, message: 'Invalid JSON map response payload.');
    }
    throw GeminiApiException(statusCode: response.statusCode, message: response.body);
  }

  /// Sends a unary generateContent request to v1beta and records `usageMetadata` once.
  Future<String> generateContent({
    required String apiKey, required String model, required List<Map<String, dynamic>> contents,
    Map<String, dynamic>? systemInstruction, Map<String, dynamic>? generationConfig,
    String? cachedContent, String? thinkingLevel, int maxOutputTokens = 16384,
    Duration timeout = const Duration(seconds: 90), String operation = 'generate_content',
  }) async {
    final cleanModel = normalizeModelId(model);
    final uri = Uri.parse('$baseUrl/models/$cleanModel:generateContent');
    final payload = _buildGeneratePayload(
      cleanModel: cleanModel, contents: contents, systemInstruction: systemInstruction,
      generationConfig: generationConfig, cachedContent: cachedContent,
      thinkingLevel: thinkingLevel, maxOutputTokens: maxOutputTokens,
    );
    try {
      final response = await _client.post(uri, headers: _headers(apiKey), body: jsonEncode(payload)).timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final usage = GeminiPayloadCodec.extractUsageMetadata(decoded, model: cleanModel, operation: operation);
        if (usage != null) _telemetry.recordRemoteUsage(usage);
        final text = GeminiPayloadCodec.extractText(decoded);
        GeminiPayloadCodec.throwIfTerminalEmptyReason(decoded, text);
        return text;
      }
      throw GeminiApiException(
        statusCode: response.statusCode,
        message: 'Unary request failed (${response.statusCode}): ${response.body}',
      );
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

  /// Streams content via SSE with automatic silent fallback to unary on network/socket errors.
  /// Records final `usageMetadata` once after completion (never double-counts on fallback).
  Stream<String> streamGenerateContent({
    required String apiKey, required String model, required List<Map<String, dynamic>> contents,
    Map<String, dynamic>? systemInstruction, Map<String, dynamic>? generationConfig,
    String? cachedContent, String? thinkingLevel, int maxOutputTokens = 16384,
    Duration timeout = const Duration(seconds: 90), String operation = 'stream_generate_content',
  }) async* {
    final cleanModel = normalizeModelId(model);
    final uri = Uri.parse('$baseUrl/models/$cleanModel:streamGenerateContent?alt=sse');
    final payload = _buildGeneratePayload(
      cleanModel: cleanModel, contents: contents, systemInstruction: systemInstruction,
      generationConfig: generationConfig, cachedContent: cachedContent,
      thinkingLevel: thinkingLevel, maxOutputTokens: maxOutputTokens,
    );
    bool streamSucceeded = false;
    final emittedChunks = <String>[];
    AiUsageMetrics? lastUsage;
    Map<String, dynamic>? lastTerminalJson;
    try {
      final request = http.Request('POST', uri)
        ..headers.addAll(_headers(apiKey))
        ..headers['Accept'] = 'text/event-stream'
        ..headers['Cache-Control'] = 'no-cache'
        ..body = jsonEncode(payload);
      final streamedResponse = await _client.send(request).timeout(timeout);
      if (streamedResponse.statusCode < 200 || streamedResponse.statusCode >= 300) {
        throw GeminiApiException(
          statusCode: streamedResponse.statusCode,
          message: await streamedResponse.stream.bytesToString(),
        );
      }
      final lines = streamedResponse.stream.transform(utf8.decoder).transform(const LineSplitter());
      await for (final line in lines.timeout(timeout)) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('data:')) continue;
        final dataStr = trimmed.substring(5).trim();
        if (dataStr.isEmpty || dataStr == '[DONE]') continue;
        final decoded = jsonDecode(dataStr) as Map<String, dynamic>;
        final usage = GeminiPayloadCodec.extractUsageMetadata(decoded, model: cleanModel, operation: operation);
        if (usage != null) lastUsage = usage;
        if (GeminiPayloadCodec.extractBlockOrFinishReason(decoded) != null) {
          lastTerminalJson = decoded;
        }
        final text = GeminiPayloadCodec.extractText(decoded);
        if (text.isNotEmpty) {
          emittedChunks.add(text);
          yield text;
        }
      }
      if (emittedChunks.isEmpty && lastTerminalJson != null) {
        GeminiPayloadCodec.throwIfTerminalEmptyReason(lastTerminalJson, '');
      }
      streamSucceeded = true;
      if (lastUsage != null) _telemetry.recordRemoteUsage(lastUsage);
    } catch (e) {
      if (e is GeminiApiException && e.statusCode >= 400 && e.statusCode < 500) {
        rethrow;
      }
      debugPrint('GeminiRestClient: SSE cut ($e), activating unary fallback');
      if (emittedChunks.isNotEmpty) {
        throw GeminiApiException(statusCode: 500, message: 'SSE stream cut mid-transfer: $e');
      }
    }
    if (!streamSucceeded && emittedChunks.isEmpty) {
      yield await generateContent(
        apiKey: apiKey, model: cleanModel, contents: contents, systemInstruction: systemInstruction,
        generationConfig: generationConfig, cachedContent: cachedContent, thinkingLevel: thinkingLevel,
        maxOutputTokens: maxOutputTokens, timeout: timeout, operation: operation,
      );
    }
  }

  /// Evaluates decision using the dedicated Gemini Decisions API (`POST /v1beta/decisions`).
  Future<Map<String, dynamic>> postDecision({
    required String apiKey, required Map<String, dynamic> body,
    String model = 'gemini-decision-2', Duration timeout = const Duration(milliseconds: 8000),
  }) async {
    final effectiveModel = normalizeModelId((body['model'] ?? model).toString());
    final payload = <String, dynamic>{...body, 'model': effectiveModel};
    final response = await _client
        .post(Uri.parse('$baseUrl/decisions'), headers: _headers(apiKey), body: jsonEncode(payload))
        .timeout(timeout);
    final decoded = _decodeJsonOrThrow(response);
    final usage = GeminiPayloadCodec.extractDecisionUsage(decoded, model: effectiveModel);
    if (usage != null) _telemetry.recordRemoteUsage(usage);
    return decoded;
  }

  /// Creates a cached content resource under `/v1beta/cachedContents`.
  Future<Map<String, dynamic>> createCachedContent({
    required String apiKey, required Map<String, dynamic> body, Duration timeout = const Duration(seconds: 15),
  }) async {
    final response = await _client
        .post(Uri.parse('$baseUrl/cachedContents'), headers: _headers(apiKey), body: jsonEncode(body))
        .timeout(timeout);
    return _decodeJsonOrThrow(response);
  }

  /// Retrieves a cached content resource by name.
  Future<Map<String, dynamic>> getCachedContent({
    required String apiKey, required String name, Duration timeout = const Duration(seconds: 10),
  }) async => _decodeJsonOrThrow(
    await _client.get(Uri.parse('$baseUrl/$name'), headers: _headers(apiKey)).timeout(timeout),
  );

  /// Deletes a cached content resource by name.
  Future<void> deleteCachedContent({
    required String apiKey, required String name, Duration timeout = const Duration(seconds: 10),
  }) async {
    final response = await _client.delete(Uri.parse('$baseUrl/$name'), headers: _headers(apiKey)).timeout(timeout);
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    throw GeminiApiException(statusCode: response.statusCode, message: response.body);
  }
}
