import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/adapters/gemini_ai_vision_adapter.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

class _InMemorySecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> _data = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _data[key];
}

class _PassThroughImageProcessor extends Fake implements ImageProcessingService {
  final List<int> recordedDimensions = [];

  @override
  Future<Uint8List> compressAndResizeAsync(
    Uint8List bytes, {
    int targetMaxDimension = 768,
    int quality = 85,
  }) async {
    recordedDimensions.add(targetMaxDimension);
    return bytes;
  }
}

class _SpyDecisionGate extends Fake implements DecisionGateService {
  int callCount = 0;
  DecisionGateResult nextResult = const DecisionGateResult(
    isFood: true,
    imageQuality: 'high',
    dishComplexity: 'simple',
    mealCategory: 'lunch',
  );

  @override
  Future<DecisionGateResult> evaluatePhoto({
    required Uint8List photoBytes,
    String? userNotes,
    Uint8List? gateImageBytes,
    String? gateImagePath,
  }) async {
    callCount++;
    return nextResult;
  }
}

void main() {
  group('GeminiVisionService Model, Timeout and System Instruction Tests', () {
    test('GeminiVisionService initializes with gemini-3.8-flash as defaultModel', () {
      final serviceDefault = GeminiVisionService(apiKey: 'dummy-key');
      expect(serviceDefault.modelName, equals('gemini-3.8-flash'));
      expect(GeminiVisionService.defaultModel, equals('gemini-3.8-flash'));
      expect(GeminiVisionService.clinicalModel, equals('gemini-3.1-pro-preview'));
      expect(GeminiVisionService.fallbackModel, equals('gemini-3.6-flash'));
      expect(serviceDefault.masterPrompt, isNull);

      final serviceCustom = GeminiVisionService(
        apiKey: 'dummy-key',
        modelName: 'gemini-3.1-pro',
        masterPrompt: 'Contexto de usuario',
      );
      expect(serviceCustom.modelName, equals('gemini-3.1-pro'));
      expect(serviceCustom.masterPrompt, equals('Contexto de usuario'));
    });

    test('resolveTimeout scales network timeout between 90s and 120s based on model tier and thinking support', () {
      // 90s default for agile/flash legacy models without thinking
      expect(GeminiVisionService.resolveTimeout('gemini-2.5-flash'), equals(const Duration(seconds: 90)));
      expect(GeminiVisionService.resolveTimeout('gemini-1.5-flash'), equals(const Duration(seconds: 90)));

      // 120s for pro / deep reasoning / clinical models and gen-3 models with thinking
      expect(GeminiVisionService.resolveTimeout('gemini-3.8-flash'), equals(const Duration(seconds: 120)));
      expect(GeminiVisionService.resolveTimeout('gemini-3.1-pro'), equals(const Duration(seconds: 120)));
      expect(GeminiVisionService.resolveTimeout('gemini-2.5-pro'), equals(const Duration(seconds: 120)));
      expect(GeminiVisionService.resolveTimeout('gemini-3-pro-preview'), equals(const Duration(seconds: 120)));
    });

    test('userFriendlyErrorMessage provides descriptive timeout handling with retry/local fallback guidance', () {
      final timeoutMessage = GeminiVisionService.userFriendlyErrorMessage(TimeoutException('Request timed out'));
      expect(timeoutMessage, contains('El tiempo de espera de análisis se agotó'));
      expect(timeoutMessage, contains('Se perdió la conexión a internet'));
      expect(timeoutMessage, contains('reintenta o usa registro manual'));

      final strTimeout = GeminiVisionService.userFriendlyErrorMessage('timeoutexception after 90000ms');
      expect(strTimeout, contains('El tiempo de espera de análisis se agotó'));
    });

    test('userFriendlyErrorMessage maps network, auth, quota and safety errors', () {
      // 1. Network errors
      expect(
        GeminiVisionService.userFriendlyErrorMessage(const SocketException('Failed host lookup')),
        contains('Se perdió la conexión a internet'),
      );
      expect(
        GeminiVisionService.userFriendlyErrorMessage('ClientException: Network is unreachable'),
        contains('Se perdió la conexión a internet'),
      );

      // 2. Auth / API Key errors
      expect(
        GeminiVisionService.userFriendlyErrorMessage('400 API key not valid'),
        contains('Tu API Key de Gemini no es válida'),
      );
      expect(
        GeminiVisionService.userFriendlyErrorMessage('PERMISSION_DENIED: 403 Forbidden'),
        contains('Tu API Key de Gemini no es válida'),
      );
      expect(
        GeminiVisionService.userFriendlyErrorMessage('401 Unauthorized: Invalid API Key'),
        contains('Tu API Key de Gemini no es válida'),
      );

      // 3. Quota / rate limit errors
      expect(
        GeminiVisionService.userFriendlyErrorMessage('429 RESOURCE_EXHAUSTED: quota exceeded'),
        contains('Límite temporal de solicitudes en Gemini'),
      );
      expect(
        GeminiVisionService.userFriendlyErrorMessage('rate limit reached'),
        contains('Límite temporal de solicitudes en Gemini'),
      );
      expect(
        GeminiVisionService.userFriendlyErrorMessage('402 insufficient credits'),
        contains('Te has quedado sin cuota o tokens disponibles en Gemini'),
      );
      expect(
        GeminiVisionService.userFriendlyErrorMessage('MAX_TOKENS: output exhausted by token limit'),
        contains('alcanzó el límite de tokens'),
      );

      // 4. Safety & detection failures
      expect(
        GeminiVisionService.userFriendlyErrorMessage('Candidate blocked due to SAFETY'),
        contains('La IA no logró identificar alimentos en la foto'),
      );
      expect(
        GeminiVisionService.userFriendlyErrorMessage('Gemini devolvió una respuesta vacía'),
        contains('La IA no logró identificar alimentos en la foto'),
      );

      // 5. Generic fallback
      expect(
        GeminiVisionService.userFriendlyErrorMessage(const FormatException('Unexpected token')),
        equals('Ocurrió un error al analizar la comida. Por favor, inténtalo nuevamente.'),
      );
    });

    test('buildSystemInstruction sin master prompt retorna baseSystemInstruction idéntica', () {
      final defaultInstruction = GeminiVisionService.buildSystemInstruction();
      expect(defaultInstruction, equals(GeminiVisionService.baseSystemInstruction));
      expect(defaultInstruction, equals(GeminiVisionService.systemInstruction));

      final emptyInstruction = GeminiVisionService.buildSystemInstruction('   ');
      expect(emptyInstruction, equals(GeminiVisionService.baseSystemInstruction));
    });

    test('buildSystemInstruction ignora Master Prompt para evitar sesgo dietético en visión', () {
      const masterPrompt = 'Usuario: Victor, déficit calórico 1573 kcal/día';
      final prompt = GeminiVisionService.buildSystemInstruction(masterPrompt);

      expect(prompt, equals(GeminiVisionService.baseSystemInstruction));
      expect(prompt, contains('Puño cerrado'));
      expect(prompt, contains('Grasa oculta condicional'));
      expect(prompt, isNot(contains('CONTEXTO BIOLÓGICO Y METAS DEL COMENSAL')));
      expect(prompt, isNot(contains('1573 kcal')));
    });

    test('System instruction preserves clinical volumetric rules and causal pipeline', () {
      const prompt = GeminiVisionService.systemInstruction;

      expect(prompt, contains('Puño cerrado'));
      expect(prompt, contains('Palma de la mano'));
      expect(prompt, contains('Pulgar'));
      expect(prompt, contains('Conversión cocido vs crudo'));
      expect(prompt, contains('Grasa oculta condicional'));
      expect(prompt, contains('Prohibición por utensilios manchados'));
      expect(prompt, isNot(contains('5g y 10g adicionales de grasa')));
      expect(prompt, contains('Porciones compartidas'));
      expect(prompt, contains('PIPELINE DE RAZONAMIENTO DESACOPLADO'));
      expect(prompt, isNot(contains('PIPELINE CAUSAL ESTRICTO')));
      expect(prompt, contains('Desglose obligatorio de ingredientes en \'items\''));
      expect(prompt, contains('PROHIBIDO fijar 200g genéricos'));
    });

    test('GeminiVisionService exposes defaultThinkingLevel and resolves thinking levels correctly', () {
      expect(GeminiVisionService.defaultThinkingLevel, equals('MEDIUM'));
      expect(GeminiVisionService.resolveThinkingLevel('gemini-3.8-flash'), equals('MEDIUM'));
      expect(GeminiVisionService.resolveThinkingLevel('gemini-3.1-pro'), equals('MEDIUM'));
      expect(GeminiVisionService.resolveThinkingLevel('gemini-3.5-flash-lite'), isNull);
      expect(GeminiVisionService.resolveThinkingLevel('gemini-2.5-flash'), isNull);

      final config = GeminiVisionService.buildCallConfig(modelName: 'gemini-3.8-flash');
      expect(config['thinking_level'], equals('MEDIUM'));
      expect(config['thinking_config'], equals({'thinking_level': 'MEDIUM'}));

      final liteConfig = GeminiVisionService.buildCallConfig(modelName: 'gemini-3.5-flash-lite');
      expect(liteConfig.containsKey('thinking_level'), isFalse);
      expect(liteConfig.containsKey('thinking_config'), isFalse);
    });

    test('analyzeVideoFramesMeal throws ArgumentError on empty frameBytesList', () async {
      final service = GeminiVisionService(apiKey: 'dummy-key');
      expect(
        () => service.analyzeVideoFramesMeal(frameBytesList: const []),
        throwsArgumentError,
      );
    });

    test('manual thinkingLevel skips DecisionGate, sends mediaResolution, and hits AiResponseCache', () async {
      var httpCalls = 0;
      Map<String, dynamic>? lastRequestBody;
      final telemetry = AiCacheTelemetry();
      final responseCache = AiResponseCache();
      final spyGate = _SpyDecisionGate();

      final mockClient = MockClient((request) async {
        httpCalls++;
        expect(request.url.path, endsWith(':generateContent'));
        lastRequestBody = jsonDecode(request.body) as Map<String, dynamic>;
        final payload = jsonEncode({
          'razonamiento_volumetrico': 'Plato de 26cm con pollo',
          'plato': 'Pollo a la plancha',
          'items': [
            {
              'alimento': 'Pollo a la plancha',
              'gramos_estimados': 150,
              'calorias': 240,
              'proteinas_g': 42,
              'carbohidratos_g': 0,
              'grasas_g': 6,
            }
          ],
        });
        return http.Response(
          jsonEncode({
            'candidates': [
              {'content': {'parts': [{'text': payload}]}}
            ],
            'usageMetadata': {'promptTokenCount': 800, 'cachedContentTokenCount': 400},
          }),
          200,
        );
      });

      final service = GeminiVisionService(
        apiKey: 'AIzaSyTest',
        restClient: GeminiRestClient(client: mockClient, telemetry: telemetry),
        decisionGate: spyGate,
        responseCache: responseCache,
        telemetry: telemetry,
        imageProcessor: _PassThroughImageProcessor(),
      );
      final photo = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 10, 20]);

      final first = await service.analyzeMealPhoto(
        rawImageBytes: photo,
        userContext: 'Sin sal extra',
        thinkingLevel: 'HIGH',
        maxOutputTokens: 16384,
      );
      final second = await service.analyzeMealPhoto(
        rawImageBytes: photo,
        userContext: 'Sin sal extra',
        thinkingLevel: 'HIGH',
        maxOutputTokens: 16384,
      );

      expect(spyGate.callCount, equals(0));
      expect(httpCalls, equals(1));
      expect(telemetry.localCacheMisses, equals(1));
      expect(telemetry.localCacheHits, equals(1));
      expect(identical(first, second), isTrue);

      final genConfig = lastRequestBody?['generationConfig'] as Map<String, dynamic>;
      expect(genConfig['temperature'], equals(1.0));
      expect(genConfig['mediaResolution'], equals('MEDIA_RESOLUTION_MEDIUM'));
      expect(genConfig['thinkingConfig'], equals({'thinkingLevel': 'HIGH'}));

      final parts = (lastRequestBody?['contents'] as List<dynamic>).first['parts'] as List<dynamic>;
      expect(parts.first['text'], isA<String>());
      expect(parts.last['inlineData'], isA<Map<String, dynamic>>());
      final sysParts = (lastRequestBody?['systemInstruction'] as Map)['parts'] as List;
      expect(sysParts.first['text'].toString(), isNot(contains('CONTEXTO BIOLÓGICO')));
    });

    test('AUTO mode propagates failOpen telemetry without polluting cache, and upgrades complex dishes to 1024px HIGH', () async {
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(_InMemorySecureStorage()));
      addTearDown(SecureStorageService.resetInstance);

      final telemetry = AiCacheTelemetry();
      final responseCache = AiResponseCache();
      final spyGate = _SpyDecisionGate();
      final imageProcessor = _PassThroughImageProcessor();
      Map<String, dynamic>? lastBody;

      final mockClient = MockClient((request) async {
        lastBody = jsonDecode(request.body) as Map<String, dynamic>;
        final payload = jsonEncode({
          'razonamiento_volumetrico': 'Guiso complejo en plato de 26cm',
          'plato': 'Estofado',
          'items': [
            {'alimento': 'Res estofada', 'gramos_estimados': 150, 'calorias': 260, 'proteinas_g': 32, 'carbohidratos_g': 4, 'grasas_g': 12},
          ],
        });
        return http.Response(
          jsonEncode({'candidates': [{'content': {'parts': [{'text': payload}]}}]}),
          200,
        );
      });

      final service = GeminiVisionService(
        apiKey: 'AIzaSyTest',
        restClient: GeminiRestClient(client: mockClient, telemetry: telemetry),
        decisionGate: spyGate,
        responseCache: responseCache,
        telemetry: telemetry,
        imageProcessor: imageProcessor,
      );
      final photo = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 11, 22]);

      spyGate.nextResult = DecisionGateResult.failOpen(reason: 'Timeout >5s');
      final failOpenRes = await service.analyzeMealPhoto(rawImageBytes: photo);
      final failOpenRes2 = await service.analyzeMealPhoto(rawImageBytes: photo);

      expect(spyGate.callCount, equals(2));
      expect(failOpenRes.decisionGateFailOpen, isTrue);
      expect(failOpenRes.decisionGateReason, equals('Timeout >5s'));
      expect(failOpenRes2.decisionGateFailOpen, isTrue);
      expect(telemetry.localCacheHits, equals(0));
      expect((lastBody?['generationConfig'] as Map)['mediaResolution'], equals('MEDIA_RESOLUTION_MEDIUM'));

      imageProcessor.recordedDimensions.clear();
      spyGate.nextResult = const DecisionGateResult(
        isFood: true, imageQuality: 'high', dishComplexity: 'complex', mealCategory: 'lunch',
      );
      final complexRes = await service.analyzeMealPhoto(rawImageBytes: photo);
      expect(complexRes.decisionGateFailOpen, isFalse);
      expect(imageProcessor.recordedDimensions, equals([768, 1024]));
      expect((lastBody?['generationConfig'] as Map)['mediaResolution'], equals('MEDIA_RESOLUTION_HIGH'));

      imageProcessor.recordedDimensions.clear();
      await service.analyzeVideoFramesMeal(
        frameBytesList: [photo, Uint8List.fromList([1, 2]), Uint8List.fromList([3, 4])],
        thinkingLevel: 'MEDIUM',
        highDetail: true,
      );
      expect(imageProcessor.recordedDimensions, equals([1024, 768, 768]));
      expect((lastBody?['generationConfig'] as Map)['mediaResolution'], equals('MEDIA_RESOLUTION_HIGH'));

      final missesBefore = telemetry.localCacheMisses;
      await service.analyzeMealPhoto(rawImageBytes: photo, thinkingLevel: 'MEDIUM', highDetail: false);
      await service.analyzeMealPhoto(rawImageBytes: photo, thinkingLevel: 'MEDIUM', highDetail: true);
      expect(telemetry.localCacheMisses, equals(missesBefore + 2));
      expect((lastBody?['generationConfig'] as Map)['mediaResolution'], equals('MEDIA_RESOLUTION_HIGH'));
    });

    test('analyzeVideoFramesMeal interleaves ES/EN angle labels for >=2 frames and omits for 1 frame', () async {
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(_InMemorySecureStorage()));
      addTearDown(SecureStorageService.resetInstance);

      final imageProcessor = _PassThroughImageProcessor();
      Map<String, dynamic>? lastBody;
      final mockClient = MockClient((request) async {
        lastBody = jsonDecode(request.body) as Map<String, dynamic>;
        final payload = jsonEncode({
          'razonamiento_volumetrico': 'Estimación 3D',
          'plato': 'Bowl',
          'items': [
            {'alimento': 'Pollo', 'gramos_estimados': 150, 'calorias': 240, 'proteinas_g': 42, 'carbohidratos_g': 0, 'grasas_g': 6},
          ],
        });
        return http.Response(
          jsonEncode({'candidates': [{'content': {'parts': [{'text': payload}]}}]}),
          200,
        );
      });
      final service = GeminiVisionService(
        apiKey: 'AIzaSyTest',
        restClient: GeminiRestClient(client: mockClient, telemetry: AiCacheTelemetry()),
        decisionGate: _SpyDecisionGate(),
        responseCache: AiResponseCache(),
        telemetry: AiCacheTelemetry(),
        imageProcessor: imageProcessor,
      );

      final f1 = Uint8List.fromList([1]);
      final f2 = Uint8List.fromList([2]);
      final f3 = Uint8List.fromList([3]);

      await service.analyzeVideoFramesMeal(frameBytesList: [f1, f2, f3], thinkingLevel: 'MEDIUM', language: 'es', highDetail: true);
      expect(imageProcessor.recordedDimensions, equals([1024, 768, 768]));
      var parts = (lastBody?['contents'] as List).first['parts'] as List;
      expect(parts.length, equals(7));
      expect(parts[1]['text'], equals('[Ángulo 1: vista cenital principal]'));
      expect(parts[2]['inlineData'], isA<Map<String, dynamic>>());
      expect(parts[3]['text'], equals('[Ángulo 2: vista lateral / altura]'));
      expect(parts[4]['inlineData'], isA<Map<String, dynamic>>());
      expect(parts[5]['text'], equals('[Ángulo 3: detalle cercano]'));
      expect(parts[6]['inlineData'], isA<Map<String, dynamic>>());

      await service.analyzeVideoFramesMeal(frameBytesList: [f1, f2, f3], thinkingLevel: 'MEDIUM', language: 'en');
      parts = (lastBody?['contents'] as List).first['parts'] as List;
      expect(parts[1]['text'], equals('[Angle 1: primary top-down view]'));
      expect(parts[3]['text'], equals('[Angle 2: side view / height]'));
      expect(parts[5]['text'], equals('[Angle 3: close-up detail]'));

      await service.analyzeVideoFramesMeal(frameBytesList: [f1], thinkingLevel: 'MEDIUM', language: 'es');
      parts = (lastBody?['contents'] as List).first['parts'] as List;
      expect(parts.length, equals(2));
      expect(parts[1]['inlineData'], isA<Map<String, dynamic>>());
    });

    test('highDetail: true prepares primary frame once without 768->1024 recompression and adapter forwards flag', () async {
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(_InMemorySecureStorage()));
      addTearDown(SecureStorageService.resetInstance);

      final imageProcessor = _PassThroughImageProcessor();
      final spyGate = _SpyDecisionGate()
        ..nextResult = const DecisionGateResult(
          isFood: true, imageQuality: 'high', dishComplexity: 'extreme', mealCategory: 'dinner',
        );
      final mockClient = MockClient((request) async {
        final payload = jsonEncode({
          'razonamiento_volumetrico': 'Plato complejo',
          'plato': 'Cazuela',
          'items': [
            {'alimento': 'Carne', 'gramos_estimados': 150, 'calorias': 260, 'proteinas_g': 32, 'carbohidratos_g': 0, 'grasas_g': 14},
          ],
        });
        return http.Response(
          jsonEncode({'candidates': [{'content': {'parts': [{'text': payload}]}}]}),
          200,
        );
      });
      final service = GeminiVisionService(
        apiKey: 'AIzaSyTest',
        restClient: GeminiRestClient(client: mockClient, telemetry: AiCacheTelemetry()),
        decisionGate: spyGate,
        responseCache: AiResponseCache(),
        telemetry: AiCacheTelemetry(),
        imageProcessor: imageProcessor,
      );
      final adapter = GeminiAiVisionAdapter(visionModelProvider: service);
      final photo = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 5, 6]);

      await adapter.analyzeMealPhoto(rawImageBytes: photo, highDetail: true);
      expect(imageProcessor.recordedDimensions, equals([1024]));

      imageProcessor.recordedDimensions.clear();
      await adapter.analyzeVideoFramesMeal(frameBytesList: [photo, Uint8List.fromList([7])], highDetail: true);
      expect(imageProcessor.recordedDimensions, equals([1024, 768]));
      expect(service, isA<IVisionModelProvider>());
    });
  });
}
