import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/ai/vision_payload_preparer.dart';
import 'package:food_tracker/core/services/media/image_processing_service.dart';

class _RecordingImageProcessor extends Fake implements ImageProcessingService {
  int calls = 0;
  final List<int> dimensions = [];
  final List<int> qualities = [];

  @override
  Future<Uint8List> compressAndResizeAsync(
    Uint8List rawBytes, {
    int targetMaxDimension = ImageProcessingService.maxDimension,
    int quality = ImageProcessingService.jpegQuality,
  }) async {
    calls++;
    dimensions.add(targetMaxDimension);
    qualities.add(quality);
    return Uint8List.fromList([0xFF, 0xD8, 0xAA, 0xFF, 0xD9]);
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
  group('VisionPayloadPreparer', () {
    late _RecordingImageProcessor processor;
    late VisionPayloadPreparer preparer;

    setUp(() {
      processor = _RecordingImageProcessor();
      preparer = VisionPayloadPreparer(imageProcessor: processor);
    });

    test('boundary: rejects empty bytes and empty frames list', () async {
      await expectLater(
        () => preparer.prepareBytes(Uint8List(0)),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        () => preparer.prepareFrames(const []),
        throwsA(isA<ArgumentError>()),
      );
      expect(processor.calls, equals(0));
    });

    test('happy path: alreadyPrepared skips re-encode and returns identical buffer', () async {
      final oversized = _minimalJpeg(width: 2400, height: 1800);
      final out = await preparer.prepareBytes(oversized, alreadyPrepared: true);

      expect(identical(out, oversized), isTrue);
      expect(processor.calls, equals(0));
    });

    test('happy path: encodes oversized payload at quality 74 and respects maxDimension', () async {
      final oversized = _minimalJpeg(width: 2048, height: 1536);

      await preparer.prepareBytes(oversized);
      await preparer.prepareBytes(oversized, highDetail: true);
      await preparer.prepareBytes(oversized, maxDimension: 512);

      expect(processor.calls, equals(3));
      expect(processor.dimensions, equals([768, 1024, 512]));
      expect(processor.qualities, equals([74, 74, 74]));
    });

    test('boundary: compact upright JPEG skips compression without alreadyPrepared flag', () async {
      final compact = _minimalJpeg(width: 768, height: 576);
      final out = await preparer.prepareBytes(compact);

      expect(identical(out, compact), isTrue);
      expect(processor.calls, equals(0));
    });

    test('edge: prepareFrames uses highDetail only on frame 0 at quality 74', () async {
      final big = _minimalJpeg(width: 1920, height: 1080);
      final out = await preparer.prepareFrames([big, big, big], highDetail: true);

      expect(out.length, equals(3));
      expect(processor.dimensions, equals([1024, 768, 768]));
      expect(processor.qualities, equals([74, 74, 74]));
    });
  });
}
