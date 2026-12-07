import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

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

  final file = await effectivePicker.pickImage(source: source);
  if (file == null) return null;

  final bytes = await file.readAsBytes();
  final compressed = await ImageProcessingService.instance.compressAndResizeAsync(bytes);
  final savedPath = await ImageProcessingService.instance.saveMealImage(
    compressed,
    mealType: mealType,
    date: date,
    mealId: mealId,
  );
  if (currentPath != null && currentPath != savedPath) {
    await ImageProcessingService.instance.deleteMealImage(currentPath);
  }
  return savedPath;
}

/// Captures or selects 2-3 meal angles via gallery multi-pick or sequential camera shots.
Future<List<Uint8List>?> pickMultiAngleMealImages({
  required BuildContext context,
  ImagePicker? picker,
  int maxAngles = 3,
}) async {
  final l10n = AppLocalizations.of(context);
  final isEn = l10n.localeName.startsWith('en');
  final effectivePicker = picker ?? ImagePicker();
  final source = await _showImageSourceSheet(context, isMultiAngle: true);
  if (source == null || !context.mounted) return null;

  if (source == ImageSource.gallery) {
    final files = await effectivePicker.pickMultiImage(limit: maxAngles);
    if (files.isEmpty) return null;
    final results = <Uint8List>[];
    for (final file in files.take(maxAngles)) {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) results.add(bytes);
    }
    return results.isEmpty ? null : results;
  }

  final first = await effectivePicker.pickImage(source: ImageSource.camera);
  if (first == null) return null;
  final firstBytes = await first.readAsBytes();
  if (firstBytes.isEmpty) return null;
  final photos = <Uint8List>[firstBytes];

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
    final next = await effectivePicker.pickImage(source: ImageSource.camera);
    if (next == null) break;
    final nextBytes = await next.readAsBytes();
    if (nextBytes.isNotEmpty) photos.add(nextBytes);
  }
  return photos;
}
