import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(NativeImageTransformBridge.channelName);
  late List<MethodCall> recordedCalls;

  setUp(() {
    recordedCalls = [];
    NativeImageTransformBridge.debugIsAndroid = true;
    NativeImageTransformBridge.debugChannel = channel;
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    NativeImageTransformBridge.resetTestOverrides();
  });

  Uint8List makeJpeg({required int width, required int height}) {
    final image = img.Image(width: width, height: height);
    img.fill(image, color: img.ColorRgb8(120, 180, 60));
    return Uint8List.fromList(img.encodeJpg(image, quality: 90));
  }

  group('ImageProcessingService Native ImageTransform Bridge', () {
    test('happy path: compressAndResizeAsync uses native transformBytes on Android', () async {
      final nativeResultBytes = Uint8List.fromList([0xFF, 0xD8, 0x01, 0x02, 0xFF, 0xD9]);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return <Object?, Object?>{
          'primaryBytes': nativeResultBytes,
          'primaryWidth': 768,
          'primaryHeight': 384,
        };
      });

      final input = makeJpeg(width: 1400, height: 700);
      final output = await ImageProcessingService.instance.compressAndResizeAsync(
        input,
        targetMaxDimension: 768,
        quality: 74,
      );

      expect(output, equals(nativeResultBytes));
      expect(recordedCalls.length, equals(1));
      expect(recordedCalls.first.method, equals('transformBytes'));
      expect((recordedCalls.first.arguments as Map)['maxDimension'], equals(768));
      expect((recordedCalls.first.arguments as Map)['quality'], equals(74));
    });

    test('boundary: compact upright JPEG skips native channel via JpegHeaderReader fast-path', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return null;
      });

      final compact = makeJpeg(width: 500, height: 400);
      final output = await ImageProcessingService.instance.compressAndResizeAsync(
        compact,
        targetMaxDimension: 768,
      );

      expect(identical(output, compact), isTrue);
      expect(recordedCalls, isEmpty);
    });

    test('happy path: compressAndResizeFileAsync parses primary and 512px thumbnail', () async {
      final primary = Uint8List.fromList([0xFF, 0xD8, 0xAA, 0xFF, 0xD9]);
      final thumb = Uint8List.fromList([0xFF, 0xD8, 0xBB, 0xFF, 0xD9]);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return <Object?, Object?>{
          'primaryBytes': primary,
          'primaryWidth': 768,
          'primaryHeight': 576,
          'thumbnailBytes': thumb,
        };
      });

      final result = await ImageProcessingService.instance.compressAndResizeFileAsync(
        '/tmp/sample.jpg',
        targetMaxDimension: 768,
        quality: 74,
        thumbnailMaxDimension: 512,
      );

      expect(result, isNotNull);
      expect(result!.primaryBytes, equals(primary));
      expect(result.thumbnailBytes, equals(thumb));
      expect(result.primaryWidth, equals(768));
      expect(recordedCalls.first.method, equals('transformFile'));
      expect((recordedCalls.first.arguments as Map)['thumbnailMaxDimension'], equals(512));
    });

    test('edge: PlatformException falls back cleanly to pure-Dart isolate compression', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        throw PlatformException(code: 'IMAGE_TRANSFORM_ERROR', message: 'decode failed');
      });

      final oversized = makeJpeg(width: 1200, height: 600);
      final result = await ImageProcessingService.instance.compressAndResizeAsync(
        oversized,
        targetMaxDimension: 600,
      );
      final decoded = img.decodeImage(result);

      expect(recordedCalls.length, equals(1));
      expect(decoded, isNotNull);
      expect(decoded!.width, equals(600));
      expect(decoded.height, equals(300));
    });

    test('edge: non-Android platform skips native bridge entirely', () async {
      NativeImageTransformBridge.debugIsAndroid = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return null;
      });

      final res = await ImageProcessingService.instance.compressAndResizeFileAsync(
        '/tmp/sample.jpg',
      );
      expect(res, isNull);
      expect(recordedCalls, isEmpty);
    });

    test('happy path: compressAndAnalyzeFileAsync uses native transformFile first and computes dHash in isolate', () async {
      final scaledJpeg = makeJpeg(width: 640, height: 480);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return <Object?, Object?>{
          'primaryBytes': scaledJpeg,
          'primaryWidth': 640,
          'primaryHeight': 480,
        };
      });

      final out = await ImageProcessingService.instance.compressAndAnalyzeFileAsync(
        '/tmp/camera_12mp.jpg',
        targetMaxDimension: 768,
        quality: 74,
      );

      expect(recordedCalls.length, equals(1));
      expect(recordedCalls.first.method, equals('transformFile'));
      expect((recordedCalls.first.arguments as Map)['inputPath'], equals('/tmp/camera_12mp.jpg'));
      expect(out.bytes, equals(scaledJpeg));
      expect(out.quality, isNotNull);
      expect(out.quality!.width, equals(640));
      expect(out.quality!.dHash, matches(RegExp(r'^[0-9a-f]{16}$')));
    });

    test('edge: compressAndAnalyzeFileAsync falls back to pure-Dart isolate on native error or non-Android', () async {
      final tempDir = await Directory.systemTemp.createTemp('preflight_fallback_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final diskFile = File('${tempDir.path}/big.jpg')
        ..writeAsBytesSync(makeJpeg(width: 1100, height: 550));

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        throw PlatformException(code: 'ERR', message: 'native failure');
      });

      final fallbackFromError = await ImageProcessingService.instance.compressAndAnalyzeFileAsync(
        diskFile.path,
        targetMaxDimension: 600,
      );
      expect(recordedCalls.length, equals(1));
      expect(fallbackFromError.quality, isNotNull);
      expect(fallbackFromError.quality!.dHash, matches(RegExp(r'^[0-9a-f]{16}$')));
      final decoded1 = img.decodeImage(fallbackFromError.bytes);
      expect(decoded1?.width, equals(600));
      expect(decoded1?.height, equals(300));

      NativeImageTransformBridge.debugIsAndroid = false;
      recordedCalls.clear();
      final fallbackDesktop = await ImageProcessingService.instance.compressAndAnalyzeFileAsync(
        diskFile.path,
        targetMaxDimension: 500,
      );
      expect(recordedCalls, isEmpty);
      expect(fallbackDesktop.quality?.dHash, matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(img.decodeImage(fallbackDesktop.bytes)?.width, equals(500));
    });

    test('happy path & boundary: compressAndAnalyzeAsync skips native for compact JPEG and uses native for oversized', () async {
      final scaledJpeg = makeJpeg(width: 768, height: 384);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return <Object?, Object?>{
          'primaryBytes': scaledJpeg,
          'primaryWidth': 768,
          'primaryHeight': 384,
        };
      });

      final compact = makeJpeg(width: 500, height: 400);
      final compactOut = await ImageProcessingService.instance.compressAndAnalyzeAsync(
        compact,
        targetMaxDimension: 768,
      );
      expect(identical(compactOut.bytes, compact), isTrue);
      expect(compactOut.quality?.dHash, matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(recordedCalls, isEmpty);

      final oversized = makeJpeg(width: 1400, height: 700);
      final oversizedOut = await ImageProcessingService.instance.compressAndAnalyzeAsync(
        oversized,
        targetMaxDimension: 768,
      );
      expect(recordedCalls.length, equals(1));
      expect(recordedCalls.first.method, equals('transformBytes'));
      expect(oversizedOut.bytes, equals(scaledJpeg));
      expect(oversizedOut.quality?.width, equals(768));
      expect(oversizedOut.quality?.dHash, matches(RegExp(r'^[0-9a-f]{16}$')));
    });

    test('happy path: single-pass native quality metrics skip Dart re-decode entirely', () async {
      // Non-decodable synthetic JPEG payload proves Dart package:image never re-decoded it.
      final opaqueJpeg = Uint8List.fromList([0xFF, 0xD8, 0x01, 0x02, 0x03, 0xFF, 0xD9]);
      final thumbJpeg = Uint8List.fromList([0xFF, 0xD8, 0x04, 0x05, 0xFF, 0xD9]);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return <Object?, Object?>{
          'primaryBytes': opaqueJpeg,
          'primaryWidth': 768,
          'primaryHeight': 576,
          'thumbnailBytes': thumbJpeg,
          'thumbnailWidth': 512,
          'thumbnailHeight': 384,
          'dHash': '0123456789ABCDEF',
          'averageLuminance': 128.5,
          'overexposedRatio': 0.04,
          'blurScore': 210.0,
        };
      });

      final direct = await ImageProcessingService.instance.compressAndResizeFileAsync(
        '/tmp/single_pass.jpg',
        targetMaxDimension: 768,
        thumbnailMaxDimension: 512,
        computeQualityMetrics: true,
      );
      expect(direct, isNotNull);
      expect(direct!.thumbnailWidth, equals(512));
      expect(direct.thumbnailHeight, equals(384));
      expect(direct.hasQualityMetrics, isTrue);
      expect(direct.dHash, equals('0123456789abcdef'));

      final out = await ImageProcessingService.instance.compressAndAnalyzeFileAsync(
        '/tmp/single_pass.jpg',
      );
      expect((recordedCalls.last.arguments as Map)['computeQualityMetrics'], isTrue);
      expect(out.bytes, equals(opaqueJpeg));
      expect(out.quality, isNotNull);
      expect(out.quality!.width, equals(768));
      expect(out.quality!.height, equals(576));
      expect(out.quality!.dHash, equals('0123456789abcdef'));
      expect(out.quality!.averageLuminance, equals(128.5));
      expect(out.quality!.overexposedRatio, equals(0.04));
      expect(out.quality!.blurScore, equals(210.0));
      expect(out.quality!.hasSoftWarning, isFalse);
    });
  });
}
