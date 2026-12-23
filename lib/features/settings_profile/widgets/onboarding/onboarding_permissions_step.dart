import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Pre-permissions primer explaining optional Camera, Microphone, and Notification access.
class OnboardingPermissionsStep extends StatelessWidget {
  final bool cameraEnabled;
  final bool microphoneEnabled;
  final bool notificationsEnabled;
  final ValueChanged<bool>? onCameraChanged;
  final ValueChanged<bool>? onMicrophoneChanged;
  final ValueChanged<bool>? onNotificationsChanged;

  const OnboardingPermissionsStep({
    super.key,
    this.cameraEnabled = false,
    this.microphoneEnabled = false,
    this.notificationsEnabled = false,
    this.onCameraChanged,
    this.onMicrophoneChanged,
    this.onNotificationsChanged,
  });

  static Future<void> showAsSheet(
    BuildContext context, {
    required bool cameraEnabled,
    required bool microphoneEnabled,
    required bool notificationsEnabled,
    required ValueChanged<bool> onCameraChanged,
    required ValueChanged<bool> onMicrophoneChanged,
    required ValueChanged<bool> onNotificationsChanged,
  }) {
    var cam = cameraEnabled;
    var mic = microphoneEnabled;
    var notif = notificationsEnabled;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final l10n = AppLocalizations.of(ctx);
          return Container(
            decoration: BoxDecoration(
              color: AppColors.surface(ctx),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(color: AppColors.border(ctx)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border(ctx), borderRadius: BorderRadius.circular(2))),
                    const SizedBox(height: 14),
                    OnboardingPermissionsStep(
                      cameraEnabled: cam,
                      microphoneEnabled: mic,
                      notificationsEnabled: notif,
                      onCameraChanged: (v) { setSheetState(() => cam = v); onCameraChanged(v); },
                      onMicrophoneChanged: (v) { setSheetState(() => mic = v); onMicrophoneChanged(v); },
                      onNotificationsChanged: (v) { setSheetState(() => notif = v); onNotificationsChanged(v); },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), padding: const EdgeInsets.symmetric(vertical: 12)),
                        child: Text(l10n.closeButton, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.display(fontSize: 14, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return VeCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.permissionsPrimerTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.display(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary(context))),
          const SizedBox(height: 4),
          Text(l10n.permissionsPrimerSubtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(context))),
          const SizedBox(height: 14),
          _PermissionRow(icon: Icons.camera_alt_outlined, title: l10n.permissionsCameraTitle, description: l10n.permissionsCameraDesc, accent: AppColors.primary, enabled: cameraEnabled, plannedLabel: l10n.permissionsStatusPlanned, skippedLabel: l10n.permissionsStatusSkipped, onChanged: onCameraChanged),
          const SizedBox(height: 10),
          _PermissionRow(icon: Icons.mic_none_rounded, title: l10n.permissionsMicTitle, description: l10n.permissionsMicDesc, accent: AppColors.fat, enabled: microphoneEnabled, plannedLabel: l10n.permissionsStatusPlanned, skippedLabel: l10n.permissionsStatusSkipped, onChanged: onMicrophoneChanged),
          const SizedBox(height: 10),
          _PermissionRow(icon: Icons.notifications_none_rounded, title: l10n.permissionsNotifTitle, description: l10n.permissionsNotifDesc, accent: AppColors.carbs, enabled: notificationsEnabled, plannedLabel: l10n.permissionsStatusPlanned, skippedLabel: l10n.permissionsStatusSkipped, onChanged: onNotificationsChanged),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.aiSurface(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.aiBorder(context))),
            child: Row(
              children: [
                Icon(Icons.auto_awesome_outlined, size: 16, color: AppColors.aiText(context)),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.permissionsAiPrivacyNote, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.aiText(context)))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  final IconData icon;
  final String title, description, plannedLabel, skippedLabel;
  final Color accent;
  final bool enabled;
  final ValueChanged<bool>? onChanged;

  const _PermissionRow({required this.icon, required this.title, required this.description, required this.accent, required this.enabled, required this.plannedLabel, required this.skippedLabel, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final accentFg = AppColors.textForAccent(context, accent);
    final statusFg = enabled ? AppColors.textForAccent(context, AppColors.success) : AppColors.textSecondary(context);
    return Semantics(
      button: onChanged != null,
      toggled: enabled,
      label: title,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!enabled),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: enabled ? accent.withValues(alpha: 0.45) : AppColors.border(context))),
          child: Row(
            children: [
              Container(width: 34, height: 34, decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(9)), child: Icon(icon, size: 18, color: accentFg)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.display(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context))), Text(description, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context)))])),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: AppColors.surface(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: enabled ? AppColors.success.withValues(alpha: 0.45) : AppColors.border(context))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(enabled ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, size: 13, color: statusFg), const SizedBox(width: 4), Text(enabled ? plannedLabel : skippedLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600, color: statusFg))]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
