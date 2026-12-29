import 'dart:io';
import 'dart:typed_data';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/image_processing_service_interface.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

/// Stateless image rename, rollback, cleanup, and multi-angle read helpers
/// for [MealDetailView] save and reanalysis flows.
abstract final class MealDetailImageHelper {
  /// Renames primary and extra meal image files when creating a meal or changing its type.
  static Future<({
    String? primaryPath,
    List<String> extraPaths,
    List<({String oldPath, String newPath})> renamedPairs,
  })> renameIfMealTypeChanged({
    required Meal? initialMeal,
    required String mealType,
    required DateTime date,
    required String? imagePath,
    required List<String> extraImagePaths,
    IImageProcessingService? imageService,
  }) async {
    final bool shouldRename = initialMeal == null || initialMeal.mealType != mealType;
    final renamedPairs = <({String oldPath, String newPath})>[];
    String? effectivePrimary = imagePath;
    final effectiveExtras = <String>[];
    final images = imageService ??
        resolveService<IImageProcessingService>(() => ImageProcessingService.instance);

    if (shouldRename && effectivePrimary != null && effectivePrimary.trim().isNotEmpty) {
      final oldPath = effectivePrimary;
      try {
        final newPath = await images.renameMealImage(
          currentPath: oldPath,
          newMealType: mealType,
          date: date,
        );
        effectivePrimary = newPath;
        if (newPath != oldPath) {
          renamedPairs.add((oldPath: oldPath, newPath: newPath));
        }
      } catch (_) {}
    }

    for (final rawPath in extraImagePaths) {
      final oldPath = rawPath.trim();
      if (oldPath.isEmpty) continue;
      if (!shouldRename) {
        effectiveExtras.add(oldPath);
        continue;
      }
      try {
        final newPath = await images.renameMealImage(
          currentPath: oldPath,
          newMealType: mealType,
          date: date,
        );
        effectiveExtras.add(newPath);
        if (newPath != oldPath) {
          renamedPairs.add((oldPath: oldPath, newPath: newPath));
        }
      } catch (_) {
        effectiveExtras.add(oldPath);
      }
    }

    return (
      primaryPath: effectivePrimary,
      extraPaths: effectiveExtras,
      renamedPairs: renamedPairs,
    );
  }

  /// Rolls back renamed image files in reverse order if database persistence fails.
  static Future<void> rollbackRenames(
    List<({String oldPath, String newPath})> renamedPairs,
  ) async {
    for (final pair in renamedPairs.reversed) {
      try {
        final renamedFile = File(pair.newPath);
        final originalFile = File(pair.oldPath);
        if (await renamedFile.exists() && !await originalFile.exists()) {
          await renamedFile.rename(pair.oldPath);
        }
      } catch (_) {}
    }
  }

  /// Deletes previously persisted image files that are no longer referenced after upsert.
  static Future<void> deleteReplacedImages({
    required Meal? initialMeal,
    required Set<String> activePaths,
    required List<({String oldPath, String newPath})> renamedPairs,
    IImageProcessingService? imageService,
  }) async {
    if (initialMeal == null) return;
    final images = imageService ??
        resolveService<IImageProcessingService>(() => ImageProcessingService.instance);
    final renamedOldPaths = renamedPairs.map((p) => p.oldPath).toSet();
    for (final oldPath in initialMeal.allImagePaths) {
      if (activePaths.contains(oldPath) || renamedOldPaths.contains(oldPath)) continue;
      await images.deleteMealImage(oldPath);
    }
  }

  /// Reads up to two extra multi-angle image files from disk for reanalysis.
  static Future<List<Uint8List>> readExtraFrames(
    List<String> extraImagePaths, {
    Future<Uint8List> Function(String path)? fileBytesReader,
  }) async {
    final frames = <Uint8List>[];
    for (final rawPath in extraImagePaths.take(2)) {
      final path = rawPath.trim();
      if (path.isEmpty) continue;
      try {
        if (fileBytesReader != null) {
          frames.add(await fileBytesReader(path));
        } else {
          final file = File(path);
          if (await file.exists()) frames.add(await file.readAsBytes());
        }
      } catch (_) {}
    }
    return frames;
  }
}
