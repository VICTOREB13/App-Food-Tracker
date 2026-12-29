import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/constants/app_constants.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/app_installer_service_interface.dart';
import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/services/platform/app_update_service.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import '../changelog_timeline.view.dart';
import 'in_app_update_dialog.dart';

/// Bento card in Settings allowing users to check for GitHub Releases.
class AppUpdateCard extends StatefulWidget {
  final String currentVersion;
  final IAppUpdateService? updateService;
  final IAppInstallerService? installerService;
  final bool embedded;

  const AppUpdateCard({
    super.key,
    this.currentVersion = AppConstants.appVersion,
    this.updateService,
    this.installerService,
    this.embedded = false,
  });

  @override
  State<AppUpdateCard> createState() => _AppUpdateCardState();
}

class _AppUpdateCardState extends State<AppUpdateCard> {
  late final IAppUpdateService _updateService;
  bool _isChecking = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _updateService = widget.updateService ??
        (getIt.isRegistered<IAppUpdateService>()
            ? getIt<IAppUpdateService>()
            : AppUpdateService.instance);
  }

  Future<void> _handleCheckUpdates() async {
    setState(() {
      _isChecking = true;
      _statusMessage = null;
    });

    try {
      final release = await _updateService.checkLatestRelease();
      if (!mounted) return;
      setState(() => _isChecking = false);

      if (release != null && _updateService.isUpdateAvailable(widget.currentVersion, release.tagName)) {
        await showInAppUpdateDialog(
          context,
          release: release,
          updateService: _updateService,
          installerService: widget.installerService,
        );
      } else {
        if (!mounted) return;
        final l10n = AppLocalizations.of(context);
        setState(() => _statusMessage = l10n.versionUpToDateStatus);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.versionUpToDateMessage(widget.currentVersion)),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() {
          _isChecking = false;
          _statusMessage = l10n.errorCheckingUpdates;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.updateCheckError(e.toString())),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.system_update_rounded, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.appUpdatesTitle,
                      style: AppTypography.display(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    Text(
                      '${l10n.installedVersionLabel(widget.currentVersion)}${_statusMessage != null ? ' • $_statusMessage' : ''}',
                      style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('check_updates_button'),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.border(context)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onPressed: _isChecking ? null : _handleCheckUpdates,
              icon: _isChecking
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                _isChecking ? l10n.checkingUpdates : l10n.checkUpdatesAction,
                style: AppTypography.body(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              key: const Key('view_changelog_button'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary(context),
                padding: const EdgeInsets.symmetric(vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ChangelogTimelineView(
                    currentVersion: widget.currentVersion,
                    updateService: _updateService,
                    installerService: widget.installerService,
                  ),
                ),
              ),
              icon: const Icon(Icons.history_rounded, size: 16),
              label: Text(
                l10n.viewChangelogAction,
                style: AppTypography.body(fontWeight: FontWeight.w600, fontSize: 12),
              ),
            ),
          ),
        ],
      );
    return widget.embedded ? Padding(padding: const EdgeInsets.all(16), child: content) : VeCard(child: content);
  }
}
