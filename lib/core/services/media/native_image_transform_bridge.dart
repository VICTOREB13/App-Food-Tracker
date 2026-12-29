import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Output payload returned by the native Android `ImageTransformHandler`.
@immutable
class NativeImageTransformOutput {
  final Uint8List? primaryBytes;
  final String? primaryPath;
  final int primaryWidth;
  final int primaryHeight;
  final Uint8List? thumbnailBytes;
  final String? thumbnailPath;
  final int thumbnailWidth;
  final int thumbnailHeight;
  final String? dHash;
  final double? averageLuminance;
  final double? overexposedRatio;
  final double? blurScore;

  const NativeImageTransformOutput({
    this.primaryBytes,
    this.primaryPath,
    this.primaryWidth = 0,
    this.primaryHeight = 0,
    this.thumbnailBytes,
    this.thumbnailPath,
    this.thumbnailWidth = 0,
    this.thumbnailHeight = 0,
    this.dHash,
    this.averageLuminance,
    this.overexposedRatio,
    this.blurScore,
  });

  static final RegExp _dHashHexPattern = RegExp(r'^[0-9a-f]{16}$');

  /// True when the native single-pass call returned valid quality + `dHash` metrics.
  bool get hasQualityMetrics =>
      dHash != null &&
      _dHashHexPattern.hasMatch(dHash!) &&
      averageLuminance != null &&
      blurScore != null;

  factory NativeImageTransformOutput.fromMap(Map<Object?, Object?> map) {
    final rawPrimary = map['primaryBytes'];
    final rawThumb = map['thumbnailBytes'];
    final rawHash = map['dHash'];
    final normalizedHash = rawHash is String ? rawHash.trim().toLowerCase() : null;
    return NativeImageTransformOutput(
      primaryBytes: rawPrimary is Uint8List
          ? rawPrimary
          : (rawPrimary is List<int> ? Uint8List.fromList(rawPrimary) : null),
      primaryPath: map['primaryPath'] as String?,
      primaryWidth: (map['primaryWidth'] as num?)?.toInt() ?? 0,
      primaryHeight: (map['primaryHeight'] as num?)?.toInt() ?? 0,
      thumbnailBytes: rawThumb is Uint8List
          ? rawThumb
          : (rawThumb is List<int> ? Uint8List.fromList(rawThumb) : null),
      thumbnailPath: map['thumbnailPath'] as String?,
      thumbnailWidth: (map['thumbnailWidth'] as num?)?.toInt() ?? 0,
      thumbnailHeight: (map['thumbnailHeight'] as num?)?.toInt() ?? 0,
      dHash: (normalizedHash != null && _dHashHexPattern.hasMatch(normalizedHash))
          ? normalizedHash
          : null,
      averageLuminance: (map['averageLuminance'] as num?)?.toDouble(),
      overexposedRatio: (map['overexposedRatio'] as num?)?.toDouble(),
      blurScore: (map['blurScore'] as num?)?.toDouble(),
    );
  }
}

/// Safe `MethodChannel` bridge for native Android two-pass `BitmapFactory`
/// decode + `ExifInterface` orientation + JPEG compression + quality metrics.
/// Returns `null` on non-Android platforms or host errors so callers can
/// transparently fall back to the pure-Dart `package:image` isolate path.
class NativeImageTransformBridge {
  NativeImageTransformBridge._();

  static const String channelName = 'com.victorengineer.foodtracker/image_transform';
  static const int defaultThumbnailQuality = 74;
  static const MethodChannel _defaultChannel = MethodChannel(channelName);

  @visibleForTesting
  static bool? debugIsAndroid;
  @visibleForTesting
  static MethodChannel? debugChannel;

  @visibleForTesting
  static void resetTestOverrides() {
    debugIsAndroid = null;
    debugChannel = null;
  }

  static bool get isAndroidPlatform => debugIsAndroid ?? Platform.isAndroid;
  static MethodChannel get _channel => debugChannel ?? _defaultChannel;

  static Future<NativeImageTransformOutput?> transformFile({
    required String inputPath,
    required int maxDimension,
    required int quality,
    int? thumbnailMaxDimension,
    int thumbnailQuality = defaultThumbnailQuality,
    String? outputPath,
    String? thumbnailOutputPath,
    bool computeQualityMetrics = false,
  }) async {
    if (!isAndroidPlatform || inputPath.trim().isEmpty) return null;
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'transformFile',
        {
          'inputPath': inputPath,
          'maxDimension': maxDimension,
          'quality': quality,
          if (thumbnailMaxDimension != null)
            'thumbnailMaxDimension': thumbnailMaxDimension,
          'thumbnailQuality': thumbnailQuality,
          if (outputPath != null) 'outputPath': outputPath,
          if (thumbnailOutputPath != null)
            'thumbnailOutputPath': thumbnailOutputPath,
          if (computeQualityMetrics) 'computeQualityMetrics': true,
        },
      );
      if (raw == null) return null;
      return NativeImageTransformOutput.fromMap(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<NativeImageTransformOutput?> transformBytes({
    required Uint8List bytes,
    required int maxDimension,
    required int quality,
    int? thumbnailMaxDimension,
    int thumbnailQuality = defaultThumbnailQuality,
    bool computeQualityMetrics = false,
  }) async {
    if (!isAndroidPlatform || bytes.isEmpty) return null;
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'transformBytes',
        {
          'bytes': bytes,
          'maxDimension': maxDimension,
          'quality': quality,
          if (thumbnailMaxDimension != null)
            'thumbnailMaxDimension': thumbnailMaxDimension,
          'thumbnailQuality': thumbnailQuality,
          if (computeQualityMetrics) 'computeQualityMetrics': true,
        },
      );
      if (raw == null) return null;
      return NativeImageTransformOutput.fromMap(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
