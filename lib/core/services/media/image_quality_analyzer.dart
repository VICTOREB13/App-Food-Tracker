import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// On-device image quality metrics and 64-bit perceptual difference hash (`dHash`).
/// Soft warnings never block legitimate dark foods (coffee, black beans, chocolate).
@immutable
class ImageQualityReport {
  final int width;
  final int height;
  final double averageLuminance;
  final double overexposedRatio;
  final double blurScore;
  final String dHash;
  final bool isLowResolution;
  final bool isBlurry;
  final bool isOverexposed;
  final bool isDark;

  const ImageQualityReport({
    required this.width,
    required this.height,
    required this.averageLuminance,
    required this.overexposedRatio,
    required this.blurScore,
    required this.dHash,
    required this.isLowResolution,
    required this.isBlurry,
    required this.isOverexposed,
    required this.isDark,
  });

  /// Builds a report from raw metrics computed natively (zero Dart re-decode).
  factory ImageQualityReport.fromMetrics({
    required int width,
    required int height,
    required double averageLuminance,
    required double overexposedRatio,
    required double blurScore,
    required String dHash,
  }) =>
      ImageQualityReport(
        width: width,
        height: height,
        averageLuminance: averageLuminance,
        overexposedRatio: overexposedRatio,
        blurScore: blurScore,
        dHash: dHash,
        isLowResolution: width < ImageQualityAnalyzer.minRecommendedDimension ||
            height < ImageQualityAnalyzer.minRecommendedDimension,
        isBlurry: blurScore < ImageQualityAnalyzer.blurVarianceThreshold,
        isOverexposed: overexposedRatio > ImageQualityAnalyzer.overexposedRatioThreshold ||
            averageLuminance > ImageQualityAnalyzer.overexposedLuminanceThreshold,
        isDark: averageLuminance < ImageQualityAnalyzer.darkLuminanceThreshold,
      );

  /// Always `false`: quality checks are soft warnings and never block dark foods.
  bool get isBlocked => false;

  /// True when any soft quality advisory should be surfaced to the user.
  bool get hasSoftWarning => isLowResolution || isBlurry || isOverexposed || isDark;

  /// Canonical warning codes for telemetry and UI localization.
  List<String> get warningCodes => [
        if (isLowResolution) 'low_resolution',
        if (isBlurry) 'blurry',
        if (isOverexposed) 'overexposed',
        if (isDark) 'dark',
      ];
}

/// Pure-Dart image quality analyzer and 64-bit `dHash` perceptual deduplicator.
class ImageQualityAnalyzer {
  ImageQualityAnalyzer._();

  static const int minRecommendedDimension = 256;
  static const double darkLuminanceThreshold = 35.0;
  static const double overexposedLuminanceThreshold = 235.0;
  static const double overexposedPixelValue = 248.0;
  static const double overexposedRatioThreshold = 0.35;
  static const double blurVarianceThreshold = 65.0;
  static const int defaultDuplicateHammingThreshold = 6;
  static const int maxDuplicateHammingThreshold = 10;
  static const int _analysisMaxSide = 96;

  static const List<int> _popcount4 = [
    0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4,
  ];

  /// Analyzes an already-decoded [img.Image] in a single pass with zero extra decoding.
  static ImageQualityReport analyzeImage(img.Image decoded) {
    final width = decoded.width;
    final height = decoded.height;
    final dHash = computeDHash(decoded);

    final small = (width > _analysisMaxSide || height > _analysisMaxSide)
        ? img.copyResize(
            decoded,
            width: width >= height ? _analysisMaxSide : null,
            height: width >= height ? null : _analysisMaxSide,
            interpolation: img.Interpolation.nearest,
          )
        : decoded;

    final sw = small.width;
    final sh = small.height;
    final totalPixels = sw * sh;
    final gray = Float32List(totalPixels);

    double lumSum = 0.0;
    int brightCount = 0;
    var idx = 0;
    for (var y = 0; y < sh; y++) {
      for (var x = 0; x < sw; x++) {
        final px = small.getPixel(x, y);
        final lum = (0.299 * px.r) + (0.587 * px.g) + (0.114 * px.b);
        gray[idx++] = lum;
        lumSum += lum;
        if (lum >= overexposedPixelValue) brightCount++;
      }
    }

    final avgLum = totalPixels > 0 ? lumSum / totalPixels : 0.0;
    final overexposedRatio = totalPixels > 0 ? brightCount / totalPixels : 0.0;
    final blurScore = _varianceOfLaplacian(gray, sw, sh);

    return ImageQualityReport(
      width: width,
      height: height,
      averageLuminance: avgLum,
      overexposedRatio: overexposedRatio,
      blurScore: blurScore,
      dHash: dHash,
      isLowResolution:
          width < minRecommendedDimension || height < minRecommendedDimension,
      isBlurry: blurScore < blurVarianceThreshold,
      isOverexposed: overexposedRatio > overexposedRatioThreshold ||
          avgLum > overexposedLuminanceThreshold,
      isDark: avgLum < darkLuminanceThreshold,
    );
  }

  /// Decodes raw [bytes] once and computes quality + `dHash`; returns `null` if invalid.
  static ImageQualityReport? analyzeBytes(Uint8List bytes) {
    if (bytes.isEmpty) return null;
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      return analyzeImage(decoded);
    } catch (_) {
      return null;
    }
  }

  /// Computes `dHash` inside a background isolate with zero UI-thread decoding.
  static Future<String?> computeDHashAsync(Uint8List bytes) =>
      Isolate.run(() => analyzeBytes(bytes)?.dHash);

  /// Single-decode compress/resize AND quality/`dHash` analysis (safe inside `Isolate.run`).
  static ({Uint8List bytes, ImageQualityReport? quality}) compressAndAnalyze(
    Uint8List rawBytes, {
    int targetMaxDimension = 768,
    int quality = 74,
    int compactBytesLimit = 350 * 1024,
  }) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return (bytes: rawBytes, quality: null);
    final report = analyzeImage(decoded);
    final orientation = decoded.hasExif ? decoded.exif.imageIfd.orientation : null;
    final needsBake = orientation != null && orientation != 1;
    final needsResize = decoded.width > targetMaxDimension || decoded.height > targetMaxDimension;
    final isJpeg = rawBytes.length >= 2 && rawBytes[0] == 0xFF && rawBytes[1] == 0xD8;
    if (isJpeg && !needsBake && !needsResize && rawBytes.length <= compactBytesLimit) {
      return (bytes: rawBytes, quality: report);
    }
    var processed = needsBake ? img.bakeOrientation(decoded) : decoded;
    if (processed.width > targetMaxDimension || processed.height > targetMaxDimension) {
      final isWider = processed.width >= processed.height;
      processed = img.copyResize(
        processed,
        width: isWider ? targetMaxDimension : null,
        height: isWider ? null : targetMaxDimension,
        interpolation: img.Interpolation.linear,
      );
    }
    return (bytes: Uint8List.fromList(img.encodeJpg(processed, quality: quality)), quality: report);
  }

  /// Computes a 64-bit horizontal gradient `dHash` encoded as 16 lowercase hex chars.
  static String computeDHash(img.Image image) {
    final grid = img.copyResize(
      image,
      width: 9,
      height: 8,
      interpolation: img.Interpolation.linear,
    );

    final out = StringBuffer();
    for (var y = 0; y < 8; y++) {
      var byte = 0;
      for (var x = 0; x < 8; x++) {
        final left = grid.getPixel(x, y);
        final right = grid.getPixel(x + 1, y);
        final leftLum = (0.299 * left.r) + (0.587 * left.g) + (0.114 * left.b);
        final rightLum =
            (0.299 * right.r) + (0.587 * right.g) + (0.114 * right.b);
        byte = (byte << 1) | (leftLum > rightLum ? 1 : 0);
      }
      out.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return out.toString();
  }

  /// Computes Hamming distance (0..64) between two 16-char hex `dHash` strings.
  /// Returns `65` when either input is null, empty, or malformed.
  static int hammingDistance(String? a, String? b) {
    if (a == null || b == null) return 65;
    final cleanA = a.trim().toLowerCase();
    final cleanB = b.trim().toLowerCase();
    if (cleanA.length != 16 || cleanB.length != 16) return 65;

    var distance = 0;
    for (var i = 0; i < 16; i++) {
      final na = _hexValue(cleanA.codeUnitAt(i));
      final nb = _hexValue(cleanB.codeUnitAt(i));
      if (na < 0 || nb < 0) return 65;
      distance += _popcount4[na ^ nb];
    }
    return distance;
  }

  static int _hexValue(int codeUnit) {
    if (codeUnit >= 48 && codeUnit <= 57) return codeUnit - 48; // '0'..'9'
    if (codeUnit >= 97 && codeUnit <= 102) return codeUnit - 87; // 'a'..'f'
    return -1;
  }

  /// Computes Variance of Laplacian over a 4-neighbor kernel on grayscale grid [gray].
  static double _varianceOfLaplacian(Float32List gray, int width, int height) {
    if (width < 3 || height < 3) return 0.0;
    var count = 0;
    double mean = 0.0;
    double m2 = 0.0;

    for (var y = 1; y < height - 1; y++) {
      final row = y * width;
      for (var x = 1; x < width - 1; x++) {
        final center = gray[row + x];
        final lap = gray[row + x - width] +
            gray[row + x + width] +
            gray[row + x - 1] +
            gray[row + x + 1] -
            (4.0 * center);
        count++;
        final delta = lap - mean;
        mean += delta / count;
        m2 += delta * (lap - mean);
      }
    }

    return count > 1 ? m2 / count : 0.0;
  }
}
