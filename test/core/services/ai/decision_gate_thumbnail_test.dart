import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/media/image_processing_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

class _InMemoryStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};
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
      data[key];
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value != null) data[key] = value;
  }
}

class _SpyImageProcessor extends Fake implements ImageProcessingService {
  int callCount = 0;
  @override
  Future<Uint8List> compressAndResizeAsync(
    Uint8List rawBytes, {
    int targetMaxDimension = 768,
    int quality = 74,
  }) async {
    callCount++;
    return rawBytes;
  }
}

Uint8List _minimalJpeg({required int width, required int height}) => Uint8List.fromList([
      0xFF, 0xD8,
      0xFF, 0xC0, 0x00, 0x0B, 0x08,
      (height >> 8) & 0xFF, height & 0xFF,
      (width >> 8) & 0xFF, width & 0xFF,
      0x01, 0x01, 0x11, 0x00,
      0xFF, 0xDA, 0x00, 0x02,
      0xFF, 0xD9,
    ]);

void main() {
  group('DecisionGateService pre-generated gate thumbnail', () {
    late SecureStorageService storage;
    late _SpyImageProcessor processor;
    late DecisionGateService service;

    setUp(() async {
      storage = SecureStorageService.withStorage(_InMemoryStorage());
      await storage.setGeminiApiKey('AIzaTestKey');
      processor = _SpyImageProcessor();
      service = DecisionGateService(
        restClient: GeminiRestClient(
          client: MockClient((_) async => http.Response(
                jsonEncode({
                  'answers': {
                    'is_food': {'type': 'noul', 'noul': 0.96},
                    'image_quality': {'type': 'choice', 'choice': 'high'},
                    'dish_complexity': {'type': 'choice', 'choice': 'medium'},
                    'meal_category': {'type': 'choice', 'choice': 'lunch'},
                  },
                }),
                200,
              )),
        ),
        secureStorage: storage,
        imageProcessor: processor,
      );
    });

    test('skips _ensureMax512 when <=512px gateImageBytes is supplied', () async {
      final largePhoto = _minimalJpeg(width: 1024, height: 768);
      final gateThumb = _minimalJpeg(width: 512, height: 384);

      final result = await service.evaluatePhoto(
        photoBytes: largePhoto,
        gateImageBytes: gateThumb,
      );

      expect(result.failOpen, isFalse);
      expect(processor.callCount, equals(0));
    });

    test('skips _ensureMax512 when <=512px gateImagePath is supplied', () async {
      final dir = await Directory.systemTemp.createTemp('gate_thumb_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final thumbFile = File('${dir.path}/gate.jpg')
        ..writeAsBytesSync(_minimalJpeg(width: 512, height: 384));

      final result = await service.evaluatePhoto(
        photoBytes: _minimalJpeg(width: 1024, height: 768),
        gateImagePath: thumbFile.path,
      );

      expect(result.failOpen, isFalse);
      expect(processor.callCount, equals(0));
    });

    test('still resizes when supplied gateImageBytes exceeds 512px', () async {
      final oversizedGate = _minimalJpeg(width: 800, height: 600);

      await service.evaluatePhoto(
        photoBytes: _minimalJpeg(width: 1024, height: 768),
        gateImageBytes: oversizedGate,
      );

      expect(processor.callCount, equals(1));
    });
  });
}
