import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';
import 'food_image_viewer_dialog.dart';

class MealImageCard extends StatelessWidget {
  final String? imagePath;
  final String? dishName;
  final VoidCallback onPickImage;
  final bool isAnalyzing;
  final String? analysisStage;
  final double? analysisProgress;

  const MealImageCard({
    super.key,
    required this.imagePath,
    this.dishName,
    required this.onPickImage,
    this.isAnalyzing = false,
    this.analysisStage,
    this.analysisProgress,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasImage = imagePath != null && File(imagePath!).existsSync();

    return Container(
      width: double.infinity,
      height: 200,
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasImage)
              GestureDetector(
                onTap: () => showFoodImageViewer(
                  context,
                  imagePath: imagePath!,
                  dishName: dishName,
                ),
                child: Hero(
                  tag: 'meal_image_inspect_${imagePath!}',
                  child: Image.file(
                    File(imagePath!),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _buildPlaceholder(context),
                  ),
                ),
              )
            else
              _buildPlaceholder(context),
            if (hasImage)
              Positioned(
                left: 12,
                bottom: 12,
                child: ElevatedButton.icon(
                  onPressed: () => showFoodImageViewer(
                    context,
                    imagePath: imagePath!,
                    dishName: dishName,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.surface(context).withValues(alpha: 0.90),
                    foregroundColor: AppColors.textPrimary(context),
                    elevation: 2,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: AppColors.border(context)),
                    ),
                  ),
                  icon: const Icon(Icons.fullscreen_rounded, size: 18),
                  label: Text(
                    l10n.inspectMeal,
                    style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            Positioned(
              right: 12,
              bottom: 12,
              child: ElevatedButton.icon(
                onPressed: onPickImage,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.surface(context).withValues(alpha: 0.90),
                  foregroundColor: AppColors.textPrimary(context),
                  elevation: 2,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: AppColors.border(context)),
                  ),
                ),
                icon: const Icon(Icons.camera_alt_outlined, size: 16),
                label: Text(
                  hasImage ? l10n.changePhoto : l10n.takePhotoAction,
                  style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            if (isAnalyzing)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.65),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        VeLoadingRing(
                          size: 60,
                          strokeWidth: 4.5,
                          color: Colors.white,
                          progress: analysisProgress,
                          child: analysisProgress != null
                              ? Text(
                                  '${(analysisProgress! * 100).toInt()}%',
                                  style: AppTypography.body(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            analysisStage ?? l10n.reanalyzingAi,
                            textAlign: TextAlign.center,
                            style: AppTypography.body(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.camera_enhance_outlined,
            size: 44,
            color: AppColors.textMuted(context),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.noMealImage,
            style: AppTypography.display(
              fontSize: 14,
              color: AppColors.textSecondary(context),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
