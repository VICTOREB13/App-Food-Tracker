import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/food_entry/services/jpeg_header_reader.dart';

/// Builds a minimal JPEG byte sequence containing optional APP1 EXIF orientation + SOF0.
Uint8List _buildSyntheticJpeg({
  required int width,
  required int height,
  int? orientation,
  bool bigEndianExif = false,
  int paddingBytes = 0,
}) {
  final out = BytesBuilder();
  out.add([0xFF, 0xD8]); // SOI

  if (orientation != null) {
    // Exif\0\0 (6) + TIFF header (8) + IFD0 count (2) + 1 entry (12) + next IFD (4) = 32 bytes
    final exif = ByteData(32);
    exif.setUint8(0, 0x45); // E
    exif.setUint8(1, 0x78); // x
    exif.setUint8(2, 0x69); // i
    exif.setUint8(3, 0x66); // f
    exif.setUint8(4, 0x00);
    exif.setUint8(5, 0x00);
    final endian = bigEndianExif ? Endian.big : Endian.little;
    exif.setUint8(6, bigEndianExif ? 0x4D : 0x49);
    exif.setUint8(7, bigEndianExif ? 0x4D : 0x49);
    exif.setUint16(8, 0x002A, endian);
    exif.setUint32(10, 8, endian); // IFD0 offset from TIFF start
    exif.setUint16(14, 1, endian); // 1 entry
    exif.setUint16(16, 0x0112, endian); // Orientation tag
    exif.setUint16(18, 3, endian); // SHORT
    exif.setUint32(20, 1, endian); // count = 1
    exif.setUint16(24, orientation, endian);
    final segLen = 2 + exif.lengthInBytes;
    out.add([0xFF, 0xE1, (segLen >> 8) & 0xFF, segLen & 0xFF]);
    out.add(exif.buffer.asUint8List());
  }

  // SOF0 baseline DCT: precision(1) + height(2) + width(2) + components(1) + 3 bytes
  out.add([
    0xFF, 0xC0, 0x00, 0x0B, 0x08,
    (height >> 8) & 0xFF, height & 0xFF,
    (width >> 8) & 0xFF, width & 0xFF,
    0x01, 0x01, 0x11, 0x00,
  ]);
  out.add([0xFF, 0xDA, 0x00, 0x02]); // SOS stops marker scan
  if (paddingBytes > 0) {
    out.add(Uint8List(paddingBytes));
  }
  out.add([0xFF, 0xD9]); // EOI
  return out.toBytes();
}

void main() {
  group('JpegHeaderReader', () {
    test('reads SOF0 dimensions and treats missing or orientation=1 EXIF as upright', () {
      final noExif = _buildSyntheticJpeg(width: 480, height: 360);
      final infoNoExif = JpegHeaderReader.read(noExif);
      expect(infoNoExif, isNotNull);
      expect(infoNoExif!.width, equals(480));
      expect(infoNoExif.height, equals(360));
      expect(infoNoExif.orientation, isNull);
      expect(infoNoExif.isUpright, isTrue);

      final uprightLe = _buildSyntheticJpeg(width: 512, height: 512, orientation: 1);
      expect(JpegHeaderReader.read(uprightLe)?.orientation, equals(1));
      expect(JpegHeaderReader.read(uprightLe)?.isUpright, isTrue);
      expect(
        JpegHeaderReader.isCompactUprightJpeg(uprightLe, maxDimension: 512, maxBytes: 64 * 1024),
        isTrue,
      );
    });

    test('detects rotated EXIF orientation in both little-endian and big-endian TIFF headers', () {
      final rotatedLe = _buildSyntheticJpeg(width: 400, height: 300, orientation: 6);
      expect(JpegHeaderReader.read(rotatedLe)?.orientation, equals(6));
      expect(JpegHeaderReader.read(rotatedLe)?.isUpright, isFalse);
      expect(
        JpegHeaderReader.isCompactUprightJpeg(rotatedLe, maxDimension: 512, maxBytes: 64 * 1024),
        isFalse,
      );

      final rotatedBe = _buildSyntheticJpeg(
        width: 400,
        height: 300,
        orientation: 8,
        bigEndianExif: true,
      );
      expect(JpegHeaderReader.read(rotatedBe)?.orientation, equals(8));
      expect(JpegHeaderReader.read(rotatedBe)?.isUpright, isFalse);
    });

    test('rejects oversized dimensions even when byte size is well under 64 KB', () {
      final hugeUnder64k = _buildSyntheticJpeg(width: 2400, height: 1800, paddingBytes: 512);
      expect(hugeUnder64k.lengthInBytes, lessThan(64 * 1024));
      expect(
        JpegHeaderReader.isCompactUprightJpeg(hugeUnder64k, maxDimension: 512, maxBytes: 64 * 1024),
        isFalse,
      );
    });

    test('returns null safely on non-JPEG and truncated/malformed payloads', () {
      expect(JpegHeaderReader.read(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])), isNull);
      expect(JpegHeaderReader.read(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xC0, 0x00])), isNull);
      expect(JpegHeaderReader.read(Uint8List(0)), isNull);
    });

    test('ImageProcessingService fast-path returns real compact upright JPEG identically', () {
      final small = img.Image(width: 320, height: 240);
      img.fill(small, color: img.ColorRgb8(12, 34, 56));
      final encoded = Uint8List.fromList(img.encodeJpg(small, quality: 80));

      final result = ImageProcessingService.instance.compressAndResize(
        encoded,
        targetMaxDimension: 768,
      );
      expect(identical(result, encoded), isTrue);
    });
  });
}
