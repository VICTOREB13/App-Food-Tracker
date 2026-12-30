import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';
import 'food_image_viewer_dialog.dart';

class MealImageCard extends StatefulWidget {
  final String? imagePath;
  final List<String> extraImagePaths;
  final String? dishName;
  final VoidCallback onPickImage;
  final bool isAnalyzing;
  final String? analysisStage;
  final double? analysisProgress;

  const MealImageCard({
    super.key,
    required this.imagePath,
    this.extraImagePaths = const [],
    this.dishName,
    required this.onPickImage,
    this.isAnalyzing = false,
    this.analysisStage,
    this.analysisProgress,
  });

  @override
  State<MealImageCard> createState() => _MealImageCardState();
}

class _MealImageCardState extends State<MealImageCard> {
  PageController? _pageController;
  int _currentIndex = 0;

  List<String> get _allPaths {
    final primary = widget.imagePath?.trim() ?? '';
    final seen = <String>{};
    final result = <String>[];
    for (final raw in [if (primary.isNotEmpty) primary, ...widget.extraImagePaths]) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) result.add(trimmed);
    }
    return result;
  }

  void _syncController(int count) {
    if (count >= 2) {
      _currentIndex = _currentIndex.clamp(0, count - 1);
      _pageController ??= PageController(initialPage: _currentIndex);
    } else {
      _currentIndex = 0;
      _pageController?.dispose();
      _pageController = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _syncController(_allPaths.length);
  }

  @override
  void didUpdateWidget(covariant MealImageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final prevIndex = _currentIndex;
    if (oldWidget.imagePath?.trim() != widget.imagePath?.trim()) _currentIndex = 0;
    _syncController(_allPaths.length);
    if (_pageController != null && prevIndex != _currentIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && (_pageController?.hasClients ?? false)) {
          _pageController!.jumpToPage(_currentIndex);
        }
      });
    }
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  void _openViewer(List<String> paths, int index) {
    showFoodImageViewer(
      context,
      imagePath: paths.first,
      imagePaths: paths.length >= 2 ? paths : null,
      initialIndex: index,
      dishName: widget.dishName,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final paths = _allPaths;
    final hasImage = paths.isNotEmpty;
    final hasMulti = paths.length >= 2;
    final buttonStyle = ElevatedButton.styleFrom(
      backgroundColor: AppColors.surface(context).withValues(alpha: 0.90),
      foregroundColor: AppColors.textPrimary(context),
      elevation: 2,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: AppColors.border(context)),
      ),
    );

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
            if (hasMulti)
              PageView.builder(
                controller: _pageController,
                itemCount: paths.length,
                onPageChanged: (i) { if (i != _currentIndex) setState(() => _currentIndex = i); },
                itemBuilder: (_, index) => _buildImageSlide(context, paths, index),
              )
            else if (hasImage)
              _buildImageSlide(context, paths, 0)
            else
              _buildPlaceholder(context),
            if (hasMulti)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_currentIndex + 1}/${paths.length}',
                    style: AppTypography.numeric(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasMulti) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < paths.length; i++)
                          Container(
                            width: i == _currentIndex ? 14 : 6,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 2.5),
                            decoration: BoxDecoration(
                              color: i == _currentIndex
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    mainAxisAlignment:
                        hasImage ? MainAxisAlignment.spaceBetween : MainAxisAlignment.end,
                    children: [
                      if (hasImage) ...[
                        Flexible(
                          child: ElevatedButton.icon(
                            onPressed: () => _openViewer(paths, _currentIndex),
                            style: buttonStyle,
                            icon: const Icon(Icons.fullscreen_rounded, size: 18),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                l10n.inspectMeal,
                                maxLines: 1,
                                style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: ElevatedButton.icon(
                          onPressed: widget.onPickImage,
                          style: buttonStyle,
                          icon: const Icon(Icons.camera_alt_outlined, size: 16),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              hasImage ? l10n.changePhoto : l10n.takePhotoAction,
                              maxLines: 1,
                              style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (widget.isAnalyzing)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.65),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        VeLoadingRing(
                          size: 60, strokeWidth: 4.5, color: Colors.white,
                          progress: widget.analysisProgress,
                          child: widget.analysisProgress != null
                              ? Text('${(widget.analysisProgress! * 100).toInt()}%',
                                  style: AppTypography.body(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))
                              : null,
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(widget.analysisStage ?? l10n.reanalyzingAi,
                            textAlign: TextAlign.center,
                            style: AppTypography.body(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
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

  Widget _buildImageSlide(BuildContext context, List<String> paths, int index) {
    final path = paths[index];
    return GestureDetector(
      onTap: () => _openViewer(paths, index),
      child: Hero(
        tag: 'meal_image_inspect_$path',
        child: Image.file(
          File(path),
          cacheWidth: 960,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildPlaceholder(context),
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
          Icon(Icons.camera_enhance_outlined, size: 44, color: AppColors.textMuted(context)),
          const SizedBox(height: 8),
          Text(l10n.noMealImage,
            style: AppTypography.display(fontSize: 14, color: AppColors.textSecondary(context), fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
