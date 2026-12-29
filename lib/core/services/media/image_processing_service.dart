import 'package:food_tracker/core/domain/meal_image_file_info.dart';
export 'package:food_tracker/core/domain/meal_image_file_info.dart';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/image_processing_service_interface.dart';
import 'package:food_tracker/core/ports/database_port.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/media/image_quality_analyzer.dart';
import 'package:food_tracker/core/services/media/jpeg_header_reader.dart';
import 'package:food_tracker/core/services/media/meal_image_file_namer.dart';
import 'package:food_tracker/core/services/media/meal_image_storage_resolver.dart';
import 'package:food_tracker/core/services/media/native_image_transform_bridge.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

export 'image_quality_analyzer.dart';
export 'meal_image_file_namer.dart';
export 'meal_image_storage_resolver.dart';
export 'native_image_transform_bridge.dart';

/// Service responsible for image resizing, compression, file persistence, and cleanup.
class ImageProcessingService implements IImageProcessingService {
  static ImageProcessingService? _mockInstance;
  static final ImageProcessingService _defaultInstance = ImageProcessingService._();

  static ImageProcessingService get instance => _mockInstance ?? _defaultInstance;

  @visibleForTesting
  static void setMockInstance(ImageProcessingService mock) => _mockInstance = mock;

  @visibleForTesting
  static void resetInstance() => _mockInstance = null;

  final IDatabasePort? _dbOverride;
  final SecureStorageService? _storageOverride;
  IDatabasePort get _db => _dbOverride ?? resolveService<IDatabasePort>(() => DatabaseService.instance);
  SecureStorageService get _storage => _storageOverride ?? resolveService<SecureStorageService>(() => SecureStorageService.instance);

  ImageProcessingService._([IDatabasePort? databaseService, SecureStorageService? storageService])
      : _dbOverride = databaseService,
        _storageOverride = storageService;
  ImageProcessingService({IDatabasePort? databaseService, SecureStorageService? storageService})
      : _dbOverride = databaseService,
        _storageOverride = storageService;

  static const int maxDimension = 768;
  static const int highDetailDimension = 1024;
  static const int jpegQuality = 74;
  static const int compactJpegBytesLimit = 350 * 1024;
  static int resolveDimension({bool highDetail = false}) =>
      highDetail ? highDetailDimension : maxDimension;
  static const String androidPublicPicturesPath =
      MealImageStorageResolver.androidPublicPicturesPath;

  // Backwards compatibility aliases to MealImageFileNamer
  static RegExp get mealImageFileNamePattern => MealImageFileNamer.mealImageFileNamePattern;
  static String getMealTypeCode(String? mealType) => MealImageFileNamer.getMealTypeCode(mealType);
  static String getMealTypeFromCode(String code) => MealImageFileNamer.getMealTypeFromCode(code);
  static String inferMealTypeByTime([DateTime? time]) => MealImageFileNamer.inferMealTypeByTime(time);
  static String normalizeFilePath(String pathOrUri) => MealImageFileNamer.normalizeFilePath(pathOrUri);
  static MealImageFileInfo? parseMealImageFileName(String path) => MealImageFileNamer.parseMealImageFileName(path);
  static bool isMealImageFileName(String path) => MealImageFileNamer.isMealImageFileName(path);
  static Future<int> getNextMealImageIndex({required Directory directory, required String year, required String month, required String day, required String typeCode}) =>
      MealImageFileNamer.getNextMealImageIndex(directory: directory, year: year, month: month, day: day, typeCode: typeCode);
  static Future<String> generateMealImageFileName({DateTime? date, String? mealType, Directory? directory, int? explicitIndex}) =>
      MealImageFileNamer.generateMealImageFileName(date: date, mealType: mealType, directory: directory, explicitIndex: explicitIndex);
  static List<MealImageFileInfo> filterMealImages(List<String> filePaths, {DateTime? date, int? year, int? month, int? day, String? mealType}) =>
      MealImageFileNamer.filterMealImages(filePaths, date: date, year: year, month: month, day: day, mealType: mealType);
  static Future<List<MealImageFileInfo>> listMealImages({required Directory directory, DateTime? date, int? year, int? month, int? day, String? mealType}) =>
      MealImageFileNamer.listMealImages(directory: directory, date: date, year: year, month: month, day: day, mealType: mealType);

  @override
  Uint8List compressAndResize(
    Uint8List rawBytes, {
    int targetMaxDimension = maxDimension,
    int quality = jpegQuality,
  }) {
    if (JpegHeaderReader.isCompactUprightJpeg(
      rawBytes,
      maxDimension: targetMaxDimension,
      maxBytes: compactJpegBytesLimit,
    )) {
      return rawBytes;
    }

    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return rawBytes;

    final int? orientation = decoded.hasExif ? decoded.exif.imageIfd.orientation : null;
    final bool needsOrientationBake = orientation != null && orientation != 1;
    final bool needsResize =
        decoded.width > targetMaxDimension || decoded.height > targetMaxDimension;
    final bool isJpeg =
        rawBytes.length >= 2 && rawBytes[0] == 0xFF && rawBytes[1] == 0xD8;

    if (isJpeg &&
        !needsOrientationBake &&
        !needsResize &&
        rawBytes.length <= compactJpegBytesLimit) {
      return rawBytes;
    }

    img.Image processed = needsOrientationBake ? img.bakeOrientation(decoded) : decoded;
    if (processed.width > targetMaxDimension || processed.height > targetMaxDimension) {
      final isWider = processed.width >= processed.height;
      processed = img.copyResize(
        processed,
        width: isWider ? targetMaxDimension : null,
        height: isWider ? null : targetMaxDimension,
        interpolation: img.Interpolation.linear,
      );
    }
    return Uint8List.fromList(img.encodeJpg(processed, quality: quality));
  }

  static ImageQualityReport? _qualityFromNative(NativeImageTransformOutput? out) {
    if (out == null || !out.hasQualityMetrics) return null;
    return ImageQualityReport.fromMetrics(
      width: out.primaryWidth, height: out.primaryHeight,
      averageLuminance: out.averageLuminance!, overexposedRatio: out.overexposedRatio ?? 0.0,
      blurScore: out.blurScore!, dHash: out.dHash!,
    );
  }
  static Future<({Uint8List bytes, ImageQualityReport? quality})> _resolveNativeOrIsolate(
    NativeImageTransformOutput? native,
    Uint8List scaled,
  ) async =>
      (bytes: scaled, quality: _qualityFromNative(native) ?? await Isolate.run(() => ImageQualityAnalyzer.analyzeBytes(scaled)));

  /// Native single-pass compression + quality/dHash; falls back to Dart isolate.
  Future<({Uint8List bytes, ImageQualityReport? quality})> compressAndAnalyzeAsync(
    Uint8List rawBytes, {int targetMaxDimension = maxDimension, int quality = jpegQuality}) async {
    if (JpegHeaderReader.isCompactUprightJpeg(rawBytes, maxDimension: targetMaxDimension, maxBytes: compactJpegBytesLimit)) {
      return _resolveNativeOrIsolate(null, rawBytes);
    }
    final native = await NativeImageTransformBridge.transformBytes(
      bytes: rawBytes, maxDimension: targetMaxDimension, quality: quality, computeQualityMetrics: true);
    final scaled = native?.primaryBytes;
    if (scaled != null && scaled.isNotEmpty) return _resolveNativeOrIsolate(native, scaled);
    return Isolate.run(() => ImageQualityAnalyzer.compressAndAnalyze(
      rawBytes, targetMaxDimension: targetMaxDimension, quality: quality, compactBytesLimit: compactJpegBytesLimit));
  }

  /// Disk native single-pass compression + quality/dHash; falls back to Dart isolate.
  Future<({Uint8List bytes, ImageQualityReport? quality})> compressAndAnalyzeFileAsync(
    String inputPath, {int targetMaxDimension = maxDimension, int quality = jpegQuality}) async {
    final native = await NativeImageTransformBridge.transformFile(
      inputPath: inputPath, maxDimension: targetMaxDimension, quality: quality, computeQualityMetrics: true);
    final scaled = native?.primaryBytes;
    if (scaled != null && scaled.isNotEmpty) return _resolveNativeOrIsolate(native, scaled);
    return Isolate.run(() => ImageQualityAnalyzer.compressAndAnalyze(
      File(inputPath).readAsBytesSync(), targetMaxDimension: targetMaxDimension, quality: quality, compactBytesLimit: compactJpegBytesLimit));
  }

  @override
  Future<Uint8List> compressAndResizeAsync(
    Uint8List rawBytes, {int targetMaxDimension = maxDimension, int quality = jpegQuality,
  }) async {
    if (JpegHeaderReader.isCompactUprightJpeg(rawBytes, maxDimension: targetMaxDimension, maxBytes: compactJpegBytesLimit)) {
      return rawBytes;
    }
    final nativeOutput = await NativeImageTransformBridge.transformBytes(
      bytes: rawBytes, maxDimension: targetMaxDimension, quality: quality);
    final primary = nativeOutput?.primaryBytes;
    if (primary != null && primary.isNotEmpty) return primary;
    return Isolate.run(() => compressAndResize(rawBytes, targetMaxDimension: targetMaxDimension, quality: quality));
  }
  /// Transforms a photo directly from disk on Android using single-pass `BitmapFactory` decode.
  Future<NativeImageTransformOutput?> compressAndResizeFileAsync(
    String inputPath, {int targetMaxDimension = maxDimension, int quality = jpegQuality,
    int? thumbnailMaxDimension, int thumbnailQuality = jpegQuality, String? outputPath,
    String? thumbnailOutputPath, bool computeQualityMetrics = false,
  }) => NativeImageTransformBridge.transformFile(
    inputPath: inputPath, maxDimension: targetMaxDimension, quality: quality,
    thumbnailMaxDimension: thumbnailMaxDimension, thumbnailQuality: thumbnailQuality,
    outputPath: outputPath, thumbnailOutputPath: thumbnailOutputPath,
    computeQualityMetrics: computeQualityMetrics);

  @override
  Future<String> saveMealImage(
    Uint8List imageBytes, {
    String? mealType,
    DateTime? date,
    String? mealId,
    int? index,
    Directory? customDirectory,
  }) async {
    final effectiveDate = date ?? DateTime.now();
    final effectiveMealType = mealType ?? MealImageFileNamer.inferMealTypeByTime(effectiveDate);
    final typeCode = MealImageFileNamer.getMealTypeCode(effectiveMealType);

    final storageMode = await _storage.getStorageMode();
    return await MealImageStorageResolver.writeImageWithAntiCollision(
      imageBytes: imageBytes,
      date: effectiveDate,
      typeCode: typeCode,
      explicitIndex: index,
      customDirectory: customDirectory,
      storageMode: storageMode,
    );
  }

  @override
  Future<int> pruneOldMealPhotos({required int retentionDays}) async {
    if (retentionDays <= 0) return 0;
    final cutoffDate = DateTime.now().subtract(Duration(days: retentionDays));
    final meals = await _db.getMealsOlderThanWithImages(cutoffDate);

    int deletedCount = 0;
    for (final meal in meals) {
      var allCleared = true;
      for (final path in meal.allImagePaths) {
        final normalized = MealImageFileNamer.normalizeFilePath(path);
        if (normalized.trim().isEmpty) continue;
        try {
          final deleted = await MealImageStorageResolver.deleteImageViaMediaStore(normalized);
          if (deleted) {
            deletedCount++;
          } else if (await File(normalized).exists()) {
            allCleared = false;
            debugPrint('[ImageProcessingService] pruneOldMealPhotos failed to delete: $normalized');
          }
        } catch (e) {
          allCleared = false;
          debugPrint('[ImageProcessingService] pruneOldMealPhotos error deleting $normalized: $e');
        }
      }
      if (allCleared) await _db.clearMealImagePath(meal.id);
    }
    return deletedCount;
  }

  @override
  Future<void> deleteMealImage(String? filePath) async {
    if (filePath == null || filePath.trim().isEmpty) return;
    try {
      await MealImageStorageResolver.deleteImageViaMediaStore(MealImageFileNamer.normalizeFilePath(filePath));
    } catch (e) {
      debugPrint('[ImageProcessingService] deleteMealImage failed: $e');
    }
  }

  @override
  Future<String> renameMealImage({
    required String currentPath,
    required String newMealType,
    DateTime? date,
  }) =>
      MealImageStorageResolver.renameImageFile(
        currentPath: currentPath,
        newMealType: newMealType,
        date: date,
      );

  @override
  Future<Result<String, ImageProcessingFailure>> saveMealImageResult(
    Uint8List imageBytes, {String? mealType, DateTime? date, String? mealId, int? index, Directory? customDirectory,
  }) async {
    try {
      return Result.ok(await saveMealImage(imageBytes, mealType: mealType, date: date, mealId: mealId, index: index, customDirectory: customDirectory));
    } catch (e, stack) {
      return Result.err(ImageProcessingFailure(message: 'Error al guardar imagen de comida: $e', cause: e, stackTrace: stack));
    }
  }

  @override
  Future<Result<Uint8List, ImageProcessingFailure>> compressAndResizeAsyncResult(
    Uint8List rawBytes, {int targetMaxDimension = maxDimension, int quality = jpegQuality,
  }) async {
    try {
      return Result.ok(await compressAndResizeAsync(rawBytes, targetMaxDimension: targetMaxDimension, quality: quality));
    } catch (e, stack) {
      return Result.err(ImageProcessingFailure(message: 'Error al procesar/comprimir imagen: $e', cause: e, stackTrace: stack));
    }
  }
}
