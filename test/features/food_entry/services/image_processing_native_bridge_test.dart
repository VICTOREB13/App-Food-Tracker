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
  });
}
