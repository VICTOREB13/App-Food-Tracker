import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_bottom_sheet_scaffold.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

class DashboardFabMenu extends StatefulWidget {
  final VoidCallback onAiPhotoScan;
  final VoidCallback? onGalleryScan;
  final VoidCallback onBarcodeScan;
  final VoidCallback onManualEntry;
  final VoidCallback? onQuickWater;
  final VoidCallback? onQuickMeal;
  final VoidCallback? onVoiceDictation;
  final VoidCallback? onVideoScan;
  final VoidCallback? onWhatToEat;

  const DashboardFabMenu({
    super.key,
    required this.onAiPhotoScan,
    this.onGalleryScan,
    required this.onBarcodeScan,
    required this.onManualEntry,
    this.onQuickWater,
    this.onQuickMeal,
    this.onVoiceDictation,
    this.onVideoScan,
    this.onWhatToEat,
  });

  @override
  State<DashboardFabMenu> createState() => _DashboardFabMenuState();
}

class _DashboardFabMenuState extends State<DashboardFabMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<_FabItem> _buildActions(BuildContext sheetContext, AppLocalizations l10n) {
    VoidCallback wrap(VoidCallback fn) => () {
          Navigator.of(sheetContext).pop();
          fn();
        };

    return <_FabItem>[
      _FabItem(Icons.camera_alt_outlined, AppColors.primary, l10n.fabCameraTitle, wrap(widget.onAiPhotoScan)),
      _FabItem(Icons.photo_library_outlined, AppColors.caloriesFlame, l10n.fabGalleryTitle, wrap(widget.onGalleryScan ?? widget.onAiPhotoScan)),
      _FabItem(Icons.qr_code_scanner, AppColors.carbs, l10n.fabBarcodeTitle, wrap(widget.onBarcodeScan)),
      _FabItem(Icons.edit_note, AppColors.protein, l10n.fabManualTitle, wrap(widget.onManualEntry)),
      _FabItem(Icons.water_drop_outlined, AppColors.water, l10n.fabWaterTitle, wrap(() => widget.onQuickWater?.call())),
      _FabItem(Icons.bolt, AppColors.carbsAmber, l10n.fabQuickTitle, wrap(() => widget.onQuickMeal?.call())),
      if (widget.onVoiceDictation != null)
        _FabItem(Icons.mic_none_rounded, AppColors.aiAccent, l10n.fabVoiceTitle, wrap(widget.onVoiceDictation!)),
      if (widget.onVideoScan != null)
        _FabItem(Icons.burst_mode_outlined, AppColors.water, l10n.fabMultiAngleTitle, wrap(widget.onVideoScan!)),
    ];
  }

  void _openSpeedDialSheet() {
    HapticFeedback.lightImpact();
    _controller.forward(from: 0.0);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext);
        final actions = _buildActions(sheetContext, l10n);

        return VeBottomSheetScaffold(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.fabSectionHeader,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: AppColors.textSecondary(sheetContext),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      tooltip: l10n.closeAction,
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(sheetContext).pop();
                      },
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (widget.onWhatToEat != null) ...[
                  _buildWhatToEatBanner(sheetContext, l10n),
                  const SizedBox(height: 12),
                ],
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    mainAxisExtent: 86,
                  ),
                  itemCount: actions.length,
                  itemBuilder: (ctx, i) => _buildGridAction(ctx, actions[i]),
                ),
              ],
            ),
          ),
        );
      },
    ).then((_) {
      if (mounted) _controller.reverse();
    });
  }

  Widget _buildWhatToEatBanner(BuildContext sheetContext, AppLocalizations l10n) {
    final aiFg = AppColors.aiText(sheetContext);
    return InkWell(
      key: const Key('what_to_eat_fab_button'),
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(sheetContext).pop();
        widget.onWhatToEat!();
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.aiSurface(sheetContext),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.aiBorder(sheetContext)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.aiFill,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.whatToEatTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.display(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: aiFg,
                    ),
                  ),
                  Text(
                    l10n.whatToEatSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(
                      fontSize: 11,
                      color: AppColors.textSecondary(sheetContext),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded, size: 14, color: aiFg),
          ],
        ),
      ),
    );
  }

  Widget _buildGridAction(BuildContext sheetContext, _FabItem item) {
    final fg = AppColors.textForAccent(sheetContext, item.iconColor);
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        item.onTap();
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle(sheetContext),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border(sheetContext)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: item.iconColor.withValues(alpha: AppColors.isDark(sheetContext) ? 0.16 : 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(item.icon, color: fg, size: 18),
            ),
            const SizedBox(height: 6),
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTypography.display(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary(sheetContext),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: Tween<double>(begin: 0.0, end: 0.125).animate(
        CurvedAnimation(parent: _controller, curve: Curves.fastOutSlowIn),
      ),
      child: FloatingActionButton(
        onPressed: _openSpeedDialSheet,
        backgroundColor: AppColors.primaryFill,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }
}

class _FabItem {
  final IconData icon;
  final Color iconColor;
  final String title;
  final VoidCallback onTap;

  const _FabItem(this.icon, this.iconColor, this.title, this.onTap);
}
