import 'dart:typed_data';

/// Lightweight JPEG dimensions and EXIF orientation extracted from headers only.
class JpegHeaderInfo {
  final int width;
  final int height;
  final int? orientation;

  const JpegHeaderInfo({
    required this.width,
    required this.height,
    this.orientation,
  });

  /// Whether the image has no EXIF rotation/flip requiring pixel baking.
  bool get isUpright => orientation == null || orientation == 1;
}

/// Pure-Dart JPEG header parser (SOF dimensions + APP1 EXIF orientation).
/// Performs zero Huffman/IDCT pixel decoding.
class JpegHeaderReader {
  JpegHeaderReader._();

  static const int _exifOrientationTag = 0x0112;

  /// Returns `true` when [bytes] is a valid upright JPEG within both
  /// [maxDimension] pixels and [maxBytes] bytes.
  static bool isCompactUprightJpeg(
    Uint8List bytes, {
    required int maxDimension,
    required int maxBytes,
  }) {
    if (bytes.lengthInBytes > maxBytes) return false;
    final info = read(bytes);
    if (info == null || !info.isUpright) return false;
    return info.width <= maxDimension && info.height <= maxDimension;
  }

  /// Parses width, height, and optional EXIF orientation from JPEG markers.
  /// Returns `null` if [bytes] is not a recognizable JPEG or headers are malformed.
  static JpegHeaderInfo? read(Uint8List bytes) {
    final len = bytes.lengthInBytes;
    if (len < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;

    int offset = 2;
    int? width;
    int? height;
    int? orientation;

    while (offset < len) {
      if (bytes[offset] != 0xFF) return null;
      while (offset < len && bytes[offset] == 0xFF) {
        offset++;
      }
      if (offset >= len) break;

      final marker = bytes[offset++];
      // Stop at Start of Scan or End of Image (zero entropy/pixel scanning).
      if (marker == 0xDA || marker == 0xD9) break;
      // Standalone markers without length payload.
      if (marker == 0x00 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8)) {
        continue;
      }

      if (offset + 2 > len) return null;
      final segLen = (bytes[offset] << 8) | bytes[offset + 1];
      if (segLen < 2 || offset + segLen > len) return null;

      final payload = offset + 2;
      final payloadLen = segLen - 2;

      if (marker == 0xE1 && orientation == null) {
        orientation = _readExifOrientation(bytes, payload, payloadLen);
      } else if (_isSofMarker(marker) && width == null) {
        if (payloadLen < 5) return null;
        final h = (bytes[payload + 1] << 8) | bytes[payload + 2];
        final w = (bytes[payload + 3] << 8) | bytes[payload + 4];
        if (w <= 0 || h <= 0) return null;
        width = w;
        height = h;
      }

      offset += segLen;
    }

    if (width == null || height == null) return null;
    return JpegHeaderInfo(width: width, height: height, orientation: orientation);
  }

  static bool _isSofMarker(int m) =>
      m == 0xC0 ||
      m == 0xC1 ||
      m == 0xC2 ||
      m == 0xC3 ||
      m == 0xC5 ||
      m == 0xC6 ||
      m == 0xC7 ||
      m == 0xC9 ||
      m == 0xCA ||
      m == 0xCB ||
      m == 0xCD ||
      m == 0xCE ||
      m == 0xCF;

  static int? _readExifOrientation(Uint8List bytes, int start, int length) {
    // Require "Exif\0\0" (6 bytes) + TIFF header (8 bytes).
    if (length < 14) return null;
    if (bytes[start] != 0x45 || // E
        bytes[start + 1] != 0x78 || // x
        bytes[start + 2] != 0x69 || // i
        bytes[start + 3] != 0x66 || // f
        bytes[start + 4] != 0x00 ||
        bytes[start + 5] != 0x00) {
      return null;
    }

    final tiff = start + 6;
    final tiffLen = length - 6;
    final endian = _detectEndian(bytes[tiff], bytes[tiff + 1]);
    if (endian == null) return null;

    final data = ByteData.sublistView(bytes, tiff, tiff + tiffLen);
    if (data.getUint16(2, endian) != 0x002A) return null;

    final ifdOffset = data.getUint32(4, endian);
    if (ifdOffset + 2 > tiffLen) return null;

    final entryCount = data.getUint16(ifdOffset, endian);
    for (var i = 0; i < entryCount; i++) {
      final entry = ifdOffset + 2 + (i * 12);
      if (entry + 12 > tiffLen) return null;
      if (data.getUint16(entry, endian) == _exifOrientationTag) {
        final type = data.getUint16(entry + 2, endian);
        if (type != 3) return null; // SHORT
        return data.getUint16(entry + 8, endian);
      }
    }
    return null;
  }

  static Endian? _detectEndian(int b0, int b1) {
    if (b0 == 0x49 && b1 == 0x49) return Endian.little; // 'II'
    if (b0 == 0x4D && b1 == 0x4D) return Endian.big; // 'MM'
    return null;
  }
}
