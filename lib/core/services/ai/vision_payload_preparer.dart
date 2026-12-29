import 'dart:typed_data';
import 'package:food_tracker/core/services/media/image_processing_service.dart';
import 'package:food_tracker/core/services/media/jpeg_header_reader.dart';

/// Shared payload preparer for multimodal vision providers and label scanning.
/// Standardizes JPEG quality to [ImageProcessingService.jpegQuality] (`74`) and
/// prevents re-encoding photos that are already prepared or compact upright JPEGs.
class VisionPayloadPreparer {
  final ImageProcessingService _imageProcessor;

  VisionPayloadPreparer({ImageProcessingService? imageProcessor})
      : _imageProcessor = imageProcessor ?? ImageProcessingService.instance;

  static final VisionPayloadPreparer instance = VisionPayloadPreparer();

  /// Prepares raw image bytes for vision API upload.
  ///
  /// - Throws [ArgumentError] when [rawBytes] is empty.
  /// - Returns [rawBytes] untouched when [alreadyPrepared] is `true`.
  /// - Skips re-encoding when [JpegHeaderReader.isCompactUprightJpeg] confirms
  ///   the payload is an upright JPEG within [maxDimension] and [maxBytes].
  /// - Otherwise resizes/compresses asynchronously at [quality] (default `74`).
  Future<Uint8List> prepareBytes(
    Uint8List rawBytes, {
    bool highDetail = false,
    int? maxDimension,
    int quality = ImageProcessingService.jpegQuality,
    int maxBytes = ImageProcessingService.compactJpegBytesLimit,
    bool alreadyPrepared = false,
  }) async {
    if (rawBytes.isEmpty) {
      throw ArgumentError.value(rawBytes, 'rawBytes', 'Image payload must not be empty');
    }
    if (alreadyPrepared) return rawBytes;

    final resolvedMaxDim =
        maxDimension ?? ImageProcessingService.resolveDimension(highDetail: highDetail);
    if (JpegHeaderReader.isCompactUprightJpeg(
      rawBytes,
      maxDimension: resolvedMaxDim,
      maxBytes: maxBytes,
    )) {
      return rawBytes;
    }
    return _imageProcessor.compressAndResizeAsync(
      rawBytes,
      targetMaxDimension: resolvedMaxDim,
      quality: quality,
    );
  }

  /// Prepares multiple video/multi-angle frames concurrently.
  /// Frame 0 honors [highDetail]; secondary frames use standard resolution.
  Future<List<Uint8List>> prepareFrames(
    List<Uint8List> rawFrames, {
    bool highDetail = false,
    int quality = ImageProcessingService.jpegQuality,
    int maxBytes = ImageProcessingService.compactJpegBytesLimit,
    bool alreadyPrepared = false,
  }) {
    if (rawFrames.isEmpty) {
      throw ArgumentError.value(rawFrames, 'rawFrames', 'Frames list must not be empty');
    }
    return Future.wait([
      prepareBytes(
        rawFrames.first,
        highDetail: highDetail,
        quality: quality,
        maxBytes: maxBytes,
        alreadyPrepared: alreadyPrepared,
      ),
      for (final frame in rawFrames.skip(1))
        prepareBytes(
          frame,
          highDetail: false,
          quality: quality,
          maxBytes: maxBytes,
          alreadyPrepared: alreadyPrepared,
        ),
    ]);
  }
}
