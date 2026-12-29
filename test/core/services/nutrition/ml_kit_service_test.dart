import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/media/image_processing_service.dart';
import 'package:food_tracker/core/services/nutrition/ml_kit_service.dart';
import 'package:food_tracker/core/services/nutrition/nutrition_label_scanner_service.dart';

class _RecordingImageProcessor extends Fake implements ImageProcessingService {
  final List<int> recordedQualities = [];
  final List<int> recordedDimensions = [];
  int fileCalls = 0;

  @override
  Future<NativeImageTransformOutput?> compressAndResizeFileAsync(
    String inputPath, {
    int targetMaxDimension = ImageProcessingService.maxDimension,
    int quality = ImageProcessingService.jpegQuality,
    int? thumbnailMaxDimension,
    int thumbnailQuality = ImageProcessingService.jpegQuality,
    String? outputPath,
    String? thumbnailOutputPath,
    bool computeQualityMetrics = false,
  }) async {
    fileCalls++;
    recordedDimensions.add(targetMaxDimension);
    recordedQualities.add(quality);
    return NativeImageTransformOutput(
      primaryBytes: Uint8List.fromList([0xFF, 0xD8, 0x01, 0xFF, 0xD9]),
    );
  }
}

class _RecordingGeminiClient extends Fake implements GeminiRestClient {
  List<Map<String, dynamic>>? lastContents;
  String? lastOperation;
  String responseText = '';
  int callCount = 0;

  @override
  Future<String> generateContent({
    required String apiKey,
    required String model,
    required List<Map<String, dynamic>> contents,
    Map<String, dynamic>? systemInstruction,
    Map<String, dynamic>? generationConfig,
    String? cachedContent,
    String? thinkingLevel,
    int maxOutputTokens = 16384,
    Duration timeout = const Duration(seconds: 90),
    String operation = 'generate_content',
  }) async {
    callCount++;
    lastContents = contents;
    lastOperation = operation;
    return responseText;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.victorengineer.foodtracker/mlkit_test');
  late MlKitService service;

  setUp(() {
    service = MlKitService(channel: channel);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    MlKitService.resetInstance();
  });

  group('MlKitService', () {
    test('happy path: OCR and barcode methods decode host responses', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        return switch (call.method) {
          'isAvailable' => true,
          'ocrFromBytes' || 'ocrFromPath' => {
              'text': 'Nutrition Facts\nCalories 100',
              'blocks': ['Nutrition Facts', 'Calories 100'],
            },
          'scanBarcodeFromPath' || 'scanBarcodeFromCamera' => '7501055300075',
          _ => null,
        };
      });

      expect(await service.isAvailable(), isTrue);
      final ocrBytes = await service.ocrFromBytes(Uint8List.fromList([1, 2, 3]));
      expect(ocrBytes?.text, contains('Calories 100'));
      expect(ocrBytes?.blocks.length, equals(2));
      expect(await service.ocrFromPath('/tmp/label.jpg'), isNotNull);
      expect(await service.scanBarcodeFromPath('/tmp/code.jpg'), equals('7501055300075'));
      expect(await service.scanBarcodeFromCamera(), equals('7501055300075'));
    });

    test('boundary: empty inputs return null without invoking platform channel', () async {
      var calls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls++;
        return null;
      });

      expect(await service.ocrFromBytes(Uint8List(0)), isNull);
      expect(await service.ocrFromPath('   '), isNull);
      expect(await service.scanBarcodeFromPath(''), isNull);
      expect(calls, equals(0));
    });

    test('edge: MissingPluginException and PlatformException degrade cleanly', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'MLKIT_OCR_ERROR', message: 'boom');
      });

      expect(await service.isAvailable(), isFalse);
      expect(await service.ocrFromBytes(Uint8List.fromList([9, 8])), isNull);
      expect(await service.scanBarcodeFromCamera(), isNull);
    });
  });

  group('NutritionLabelScannerService ML Kit 3-stage pipeline', () {
    test('stage 1: confident local ML Kit OCR skips LLM call completely', () async {
      const payload = {
        'text': 'Información Nutricional\nAvena Quaker\nPorción: 40 g\n'
            'Calorías: 150 kcal\nProteínas: 5 g\n'
            'Carbohidratos totales: 27 g\nGrasa total: 2.5 g',
        'blocks': <String>[],
      };
      Future<Object?> handler(MethodCall call) async => payload;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, handler);

      final fakeClient = _RecordingGeminiClient();
      final scanner = NutritionLabelScannerService(
        apiKey: 'test-key',
        restClient: fakeClient,
        mlKitService: service,
      );

      final item = await scanner.scanNutritionLabel(
        imageBytes: Uint8List.fromList([0xFF, 0xD8, 0x01, 0xFF, 0xD9]),
      );

      expect(item, isNotNull);
      expect(item!.calories, equals(150.0));
      expect(fakeClient.callCount, equals(0));
    });

    test('stage 2: Atwater failure falls back to text-only LLM with zero image tokens', () async {
      const payload = {
        'text': 'Nutrition Facts\nWeird Bar\nCalories: 480\n'
            'Protein: 2 g\nTotal Carbohydrate: 4 g\nTotal Fat: 1 g',
        'blocks': <String>[],
      };
      Future<Object?> handler(MethodCall call) async => payload;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, handler);

      final fakeClient = _RecordingGeminiClient()
        ..responseText = json.encode({
          'nombre_producto': 'Weird Bar',
          'calorias': 220,
          'proteinas': 10,
          'carbohidratos': 26,
          'grasas': 8,
        });

      final scanner = NutritionLabelScannerService(
        apiKey: 'test-key',
        restClient: fakeClient,
        mlKitService: service,
      );

      final item = await scanner.scanNutritionLabel(
        imageBytes: Uint8List.fromList([0xFF, 0xD8, 0x01, 0xFF, 0xD9]),
      );

      expect(item, isNotNull);
      expect(item!.name, equals('Weird Bar'));
      expect(fakeClient.callCount, equals(1));
      expect(fakeClient.lastOperation, equals('nutrition_label_ocr_text_fallback'));
      final encodedPayload = json.encode(fakeClient.lastContents);
      expect(encodedPayload, isNot(contains('inlineData')));
    });

    test('imagePath invokes ocrFromPath (never ocrFromBytes) and Stage 3 uses quality 74', () async {
      final methods = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return null; // force Stage 3 vision fallback
      });

      final fakeClient = _RecordingGeminiClient()
        ..responseText = json.encode({
          'nombre_producto': 'Fallback Snack',
          'calorias': 180,
          'proteinas': 6,
          'carbohidratos': 22,
          'grasas': 7,
        });
      final recorder = _RecordingImageProcessor();
      final scanner = NutritionLabelScannerService(
        apiKey: 'test-key',
        restClient: fakeClient,
        mlKitService: service,
        imageProcessor: recorder,
      );

      final item = await scanner.scanNutritionLabel(imagePath: '/tmp/label_cam.jpg');

      expect(item?.name, equals('Fallback Snack'));
      expect(methods, equals(['ocrFromPath']));
      expect(recorder.fileCalls, equals(1));
      expect(recorder.recordedDimensions, equals([768]));
      expect(recorder.recordedQualities, equals([74]));
    });

    test('boundary: throws ArgumentError when both imagePath and imageBytes are absent', () async {
      final scanner = NutritionLabelScannerService(
        apiKey: 'test-key',
        restClient: _RecordingGeminiClient(),
        mlKitService: service,
      );

      await expectLater(
        () => scanner.scanNutritionLabel(),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
