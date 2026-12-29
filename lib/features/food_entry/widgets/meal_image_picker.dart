import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/image_processing_service_interface.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

const double _pickerMaxDimension = 1280;
const int _pickerImageQuality = 85;

Future<XFile?> _pickSingleSafely(ImagePicker picker, ImageSource source) async {
  try {
    return await picker.pickImage(
      source: source,
      maxWidth: _pickerMaxDimension,
      maxHeight: _pickerMaxDimension,
      imageQuality: _pickerImageQuality,
    );
  } catch (e) {
    debugPrint('[MealImagePicker] pickImage failed ($source): $e');
    return null;
  }
}

Future<List<XFile>> _pickMultiSafely(ImagePicker picker, int limit) async {
  try {
    return await picker.pickMultiImage(
      maxWidth: _pickerMaxDimension,
      maxHeight: _pickerMaxDimension,
      imageQuality: _pickerImageQuality,
      limit: limit,
    );
  } catch (e) {
    debugPrint('[MealImagePicker] pickMultiImage failed: $e');
    return const [];
  }
}

Future<({Uint8List bytes, bool compressed})?> _processPickedFileToBytes(
  XFile file, {
  IImageProcessingService? imageService,
}) async {
  final filePath = file.path.trim();
  try {
    if (filePath.isNotEmpty && File(filePath).existsSync() && imageService is ImageProcessingService) {
      final native = await imageService.compressAndResizeFileAsync(
        filePath,
        targetMaxDimension: ImageProcessingService.maxDimension,
        quality: ImageProcessingService.jpegQuality,
      );
      final primary = native?.primaryBytes;
      if (primary != null && primary.isNotEmpty) {
        return (bytes: primary, compressed: true);
      }
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    return (bytes: bytes, compressed: false);
  } catch (e) {
    debugPrint('[MealImagePicker] Failed to process picked file: $e');
    return null;
  } finally {
    try {
      if (filePath.isNotEmpty) {
        final tempFile = File(filePath);
        if (tempFile.existsSync()) tempFile.deleteSync();
      }
    } catch (_) {}
  }
}

Future<ImageSource?> _showImageSourceSheet(BuildContext context, {bool isMultiAngle = false}) {
  final l10n = AppLocalizations.of(context);
  final isEn = l10n.localeName.startsWith('en');
  return showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: AppColors.surface(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined),
            title: Text(isMultiAngle
                ? (isEn ? '${l10n.cameraLabel} (2-3 angles)' : '${l10n.cameraLabel} (2-3 ángulos)')
                : l10n.cameraLabel),
            onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(isMultiAngle
                ? (isEn ? '${l10n.galleryLabel} (2-3 photos)' : '${l10n.galleryLabel} (2-3 fotos)')
                : l10n.galleryLabel),
            onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
}

Future<String?> pickAndSaveMealImage({
  required BuildContext context,
  required String mealType,
  required DateTime date,
  String? mealId,
  String? currentPath,
  ImagePicker? picker,
}) async {
  final effectivePicker = picker ?? ImagePicker();
  final source = await _showImageSourceSheet(context);
  if (source == null) return null;

  final file = await _pickSingleSafely(effectivePicker, source);
  if (file == null) return null;

  final imageService = resolveService<IImageProcessingService>(() => ImageProcessingService.instance);
  final processed = await _processPickedFileToBytes(file, imageService: imageService);
  if (processed == null || processed.bytes.isEmpty) return null;
  final compressed = processed.compressed
      ? processed.bytes
      : await imageService.compressAndResizeAsync(processed.bytes);
  return imageService.saveMealImage(
    compressed,
    mealType: mealType,
    date: date,
    mealId: mealId,
  );
}

/// Captures or selects 2-3 meal angles via gallery multi-pick or sequential camera shots.
/// Processes picked `file.path` entries concurrently using the native 2-thread executor.
Future<List<Uint8List>?> pickMultiAngleMealImages({
  required BuildContext context,
  ImagePicker? picker,
  int maxAngles = 3,
}) async {
  final l10n = AppLocalizations.of(context);
  final isEn = l10n.localeName.startsWith('en');
  final effectivePicker = picker ?? ImagePicker();
  final imageService = resolveService<IImageProcessingService>(() => ImageProcessingService.instance);
  final source = await _showImageSourceSheet(context, isMultiAngle: true);
  if (source == null || !context.mounted) return null;

  if (source == ImageSource.gallery) {
    final files = await _pickMultiSafely(effectivePicker, maxAngles);
    if (files.isEmpty) return null;
    final processed = await Future.wait(
      files.take(maxAngles).map((f) => _processPickedFileToBytes(f, imageService: imageService)),
    );
    final results = [
      for (final item in processed)
        if (item != null && item.bytes.isNotEmpty) item.bytes,
    ];
    return results.isEmpty ? null : results;
  }

  final first = await _pickSingleSafely(effectivePicker, ImageSource.camera);
  if (first == null) return null;
  final firstProcessed = await _processPickedFileToBytes(first, imageService: imageService);
  if (firstProcessed == null || firstProcessed.bytes.isEmpty) return null;
  final photos = <Uint8List>[firstProcessed.bytes];

  while (photos.length < maxAngles) {
    if (!context.mounted) break;
    final addMore = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEn
            ? 'Angle ${photos.length}/$maxAngles ready'
            : 'Ángulo ${photos.length}/$maxAngles listo'),
        content: Text(isEn
            ? 'Add a side angle for better 3D volume.'
            : 'Agrega otro ángulo para mejor cálculo 3D.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isEn ? 'Done' : 'Listo'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isEn ? 'Add angle' : 'Otro ángulo'),
          ),
        ],
      ),
    );
    if (addMore != true) break;
    final next = await _pickSingleSafely(effectivePicker, ImageSource.camera);
    if (next == null) break;
    final nextProcessed = await _processPickedFileToBytes(next, imageService: imageService);
    if (nextProcessed != null && nextProcessed.bytes.isNotEmpty) photos.add(nextProcessed.bytes);
  }
  return photos;
}

/// Recovers camera image bytes when Android recreates the activity mid-capture.
Future<Uint8List?> recoverLostCameraImageBytes({ImagePicker? picker}) async {
  try {
    final response = await (picker ?? ImagePicker()).retrieveLostData();
    if (response.isEmpty) return null;
    final files = response.files;
    final target = response.file ?? (files != null && files.isNotEmpty ? files.first : null);
    if (target == null) {
      if (response.exception != null) {
        debugPrint('[MealImagePicker] Lost camera data exception: ${response.exception}');
      }
      return null;
    }
    final imageService = resolveService<IImageProcessingService>(() => ImageProcessingService.instance);
    final processed = await _processPickedFileToBytes(target, imageService: imageService);
    return (processed == null || processed.bytes.isEmpty) ? null : processed.bytes;
  } catch (e) {
    debugPrint('[MealImagePicker] recoverLostCameraImageBytes failed: $e');
    return null;
  }
}
