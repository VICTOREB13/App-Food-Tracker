import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:food_tracker/core/models/storage_mode.dart';
import 'package:food_tracker/features/food_entry/services/meal_image_file_namer.dart';

/// Resolves directories and executes atomic filesystem operations for meal photos.
class MealImageStorageResolver {
  static const String androidPublicPicturesPath = '/storage/emulated/0/Pictures/FoodTracker/images';
  static const String androidPublicRelativePath = 'Pictures/FoodTracker/images';
  static const MethodChannel mediaStoreChannel = MethodChannel('com.victorengineer.foodtracker/media_store');

  @visibleForTesting
  static bool? debugIsAndroid;
  @visibleForTesting
  static Future<Directory> Function()? debugDocsDir;
  @visibleForTesting
  static Future<String?> Function(List<int> bytes, String relativePath, String displayName, String mimeType)? debugSaveToGallery;
  @visibleForTesting
  static Future<bool> Function(String path)? debugDeletePublicImage;
  @visibleForTesting
  static Future<bool> Function(String path)? debugScanFile;

  @visibleForTesting
  static void resetTestOverrides() {
    debugIsAndroid = null;
    debugDocsDir = null;
    debugSaveToGallery = null;
    debugDeletePublicImage = null;
    debugScanFile = null;
  }

  static bool get _isAndroid => debugIsAndroid ?? Platform.isAndroid;

  static Future<Directory> _docsDir() async =>
      debugDocsDir != null ? await debugDocsDir!() : await getApplicationDocumentsDirectory();

  static Future<List<Directory>> _publicCandidateDirectories() async {
    final dirs = <Directory>[Directory(androidPublicPicturesPath)];
    try {
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) dirs.add(Directory(p.join(extDir.path, 'Pictures', 'FoodTracker', 'images')));
    } catch (_) {}
    try {
      final extDirs = await getExternalStorageDirectories(type: StorageDirectory.pictures);
      if (extDirs != null && extDirs.isNotEmpty) dirs.add(Directory(p.join(extDirs.first.path, 'FoodTracker', 'images')));
    } catch (_) {}
    return dirs;
  }

  static Future<List<Directory>> getCandidateDirectories({
    Directory? customDirectory,
    StorageMode storageMode = StorageMode.public,
  }) async {
    final candidateDirs = <Directory>[];
    if (customDirectory != null) candidateDirs.add(customDirectory);
    if (storageMode == StorageMode.public && _isAndroid) candidateDirs.addAll(await _publicCandidateDirectories());
    try {
      final appDir = await _docsDir();
      candidateDirs.add(Directory(p.join(appDir.path, 'Pictures', 'FoodTracker', 'images')));
    } catch (_) {}
    if (candidateDirs.isEmpty) candidateDirs.add(Directory(p.join(Directory.systemTemp.path, 'Pictures', 'FoodTracker', 'images')));
    return candidateDirs;
  }

  static Future<String?> _saveViaMediaStore(List<int> imageBytes, String relativePath, String displayName, String mimeType) async {
    if (imageBytes.isEmpty) return null;
    try {
      final bytes = imageBytes is Uint8List ? imageBytes : Uint8List.fromList(imageBytes);
      final savedPath = debugSaveToGallery != null
          ? await debugSaveToGallery!(bytes, relativePath, displayName, mimeType)
          : await mediaStoreChannel.invokeMethod<String>('saveImageToPublicGallery', {
              'bytes': bytes,
              'relativePath': relativePath,
              'displayName': displayName,
              'mimeType': mimeType,
            });
      return (savedPath == null || savedPath.trim().isEmpty) ? null : savedPath;
    } catch (e) {
      debugPrint('[MealImageStorageResolver] MediaStore save failed: $e');
      return null;
    }
  }

  static Future<bool> scanImageFile(String filePath) async {
    final clean = MealImageFileNamer.normalizeFilePath(filePath);
    if (clean.trim().isEmpty || !_isAndroid) return false;
    try {
      if (debugScanFile != null) return await debugScanFile!(clean);
      return await mediaStoreChannel.invokeMethod<bool>('scanFile', {'filePath': clean}) ?? true;
    } catch (e) {
      debugPrint('[MealImageStorageResolver] MediaStore scan failed: $e');
      return false;
    }
  }

  static bool isAndroidPublicPath(String path) {
    if (!_isAndroid) return false;
    final clean = MealImageFileNamer.normalizeFilePath(path);
    return clean == androidPublicPicturesPath || clean.startsWith('$androidPublicPicturesPath/');
  }

  static Future<bool> deleteImageViaMediaStore(String path) async {
    final normalized = MealImageFileNamer.normalizeFilePath(path);
    if (normalized.trim().isEmpty) return false;
    var deleted = false;
    if (isAndroidPublicPath(normalized)) {
      try {
        deleted = debugDeletePublicImage != null
            ? await debugDeletePublicImage!(normalized)
            : (await mediaStoreChannel.invokeMethod<bool>('deletePublicImage', {'filePath': normalized}) ?? false);
      } catch (e) {
        debugPrint('[MealImageStorageResolver] MediaStore delete failed: $e');
      }
    }
    try {
      final file = File(normalized);
      if (await file.exists()) {
        await file.delete();
        deleted = true;
      }
    } catch (e) {
      debugPrint('[MealImageStorageResolver] File delete failed for $normalized: $e');
    }
    return deleted;
  }

  static String _fileName(String year, String month, String day, String typeCode, int index) =>
      '${year}_${month}_${day}_${typeCode}_${index.toString().padLeft(2, '0')}.jpg';

  static Future<String> _collisionFreeFileName(
    Directory directory,
    String year,
    String month,
    String day,
    String typeCode,
    int? explicitIndex,
  ) async {
    var targetIndex = explicitIndex != null && explicitIndex > 0
        ? explicitIndex
        : await MealImageFileNamer.getNextMealImageIndex(
            directory: directory, year: year, month: month, day: day, typeCode: typeCode);
    var fileName = _fileName(year, month, day, typeCode, targetIndex);
    while (await File(p.join(directory.path, fileName)).exists() ||
        await File(p.join(directory.path, p.setExtension(fileName, '.jpeg'))).exists()) {
      fileName = _fileName(year, month, day, typeCode, ++targetIndex);
    }
    return fileName;
  }

  static Future<String> _writeToDirectory(
    Directory dir,
    List<int> imageBytes,
    String year,
    String month,
    String day,
    String typeCode,
    int? explicitIndex,
  ) async {
    if (!await dir.exists()) await dir.create(recursive: true);
    final fileName = await _collisionFreeFileName(dir, year, month, day, typeCode, explicitIndex);
    final filePath = p.join(dir.path, fileName);
    await File(filePath).writeAsBytes(imageBytes, flush: true);
    return filePath;
  }

  static Future<String> writeImageWithAntiCollision({
    required List<int> imageBytes,
    required DateTime date,
    required String typeCode,
    int? explicitIndex,
    Directory? customDirectory,
    StorageMode storageMode = StorageMode.public,
  }) async {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    if (customDirectory == null && storageMode == StorageMode.public && _isAndroid) {
      return _writePublicAndroidImage(imageBytes, year, month, day, typeCode, explicitIndex);
    }
    final candidateDirs = await getCandidateDirectories(customDirectory: customDirectory, storageMode: storageMode);
    Object? lastError;
    for (final dir in candidateDirs) {
      try {
        return await _writeToDirectory(dir, imageBytes, year, month, day, typeCode, explicitIndex);
      } catch (e) {
        lastError = e;
      }
    }
    throw StateError('No se pudo guardar la imagen: $lastError');
  }

  static Future<String> _writePublicAndroidImage(
    List<int> imageBytes,
    String year,
    String month,
    String day,
    String typeCode,
    int? explicitIndex,
  ) async {
    String? mediaStoreFailure;
    try {
      final fileName = await _collisionFreeFileName(Directory(androidPublicPicturesPath), year, month, day, typeCode, explicitIndex);
      final savedPath = await _saveViaMediaStore(imageBytes, androidPublicRelativePath, fileName, 'image/jpeg');
      if (savedPath != null) return savedPath;
      mediaStoreFailure = 'MediaStore returned no path';
    } catch (e) {
      mediaStoreFailure = '$e';
    }
    Object? lastError;
    for (final dir in await _publicCandidateDirectories()) {
      try {
        final path = await _writeToDirectory(dir, imageBytes, year, month, day, typeCode, explicitIndex);
        if (isAndroidPublicPath(path)) await scanImageFile(path);
        return path;
      } catch (e) {
        lastError = e;
      }
    }
    final fallbackDirs = <Directory>[];
    try {
      final appDir = await _docsDir();
      fallbackDirs.add(Directory(p.join(appDir.path, 'Pictures', 'FoodTracker', 'images')));
    } catch (_) {}
    fallbackDirs.add(Directory(p.join(Directory.systemTemp.path, 'Pictures', 'FoodTracker', 'images')));
    for (final dir in fallbackDirs) {
      try {
        final fallbackPath = await _writeToDirectory(dir, imageBytes, year, month, day, typeCode, explicitIndex);
        debugPrint('[MealImageStorageResolver] WARNING: Public gallery save failed, fell back to private storage: $fallbackPath');
        return fallbackPath;
      } catch (e) {
        lastError = e;
      }
    }
    throw StateError('No se pudo guardar la imagen (public: $mediaStoreFailure; fallback: $lastError)');
  }

  static Future<void> _scanRenamedPublicFiles(String oldPath, String newPath) async {
    if (!_isAndroid) return;
    if (isAndroidPublicPath(newPath)) await scanImageFile(newPath);
    if (isAndroidPublicPath(oldPath)) await scanImageFile(oldPath);
  }

  static Future<String> renameImageFile({
    required String currentPath,
    required String newMealType,
    DateTime? date,
  }) async {
    try {
      final cleanPath = MealImageFileNamer.normalizeFilePath(currentPath);
      final file = File(cleanPath);
      if (!await file.exists()) return currentPath;
      final info = MealImageFileNamer.parseMealImageFileName(cleanPath);
      final effectiveDate = date ?? info?.date ?? DateTime.now();
      final year = effectiveDate.year.toString().padLeft(4, '0');
      final month = effectiveDate.month.toString().padLeft(2, '0');
      final day = effectiveDate.day.toString().padLeft(2, '0');
      final targetCode = MealImageFileNamer.getMealTypeCode(newMealType);
      if (info != null && info.year == year && info.month == month && info.day == day && info.typeCode == targetCode) {
        return currentPath;
      }
      final dir = file.parent;
      final candidateName = await _collisionFreeFileName(dir, year, month, day, targetCode, null);
      final newPath = p.join(dir.path, candidateName);
      try {
        final renamedFile = await file.rename(newPath);
        await _scanRenamedPublicFiles(cleanPath, renamedFile.path);
        return renamedFile.path;
      } catch (_) {
        try {
          await file.copy(newPath);
          await file.delete();
          await _scanRenamedPublicFiles(cleanPath, newPath);
          return newPath;
        } catch (_) {
          return currentPath;
        }
      }
    } catch (_) {
      return currentPath;
    }
  }
}
