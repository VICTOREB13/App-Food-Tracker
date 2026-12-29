import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/app_installer_service_interface.dart';
import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/core/services/platform/app_installer_service.dart';
import 'package:food_tracker/core/services/platform/app_update_service.dart';
import 'package:food_tracker/core/services/platform/changelog_parser.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'changelog_sections_view.dart';

/// Opens the in-app updater modal dialog.
Future<void> showInAppUpdateDialog(
  BuildContext context, {
  required GitHubReleaseModel release,
  IAppUpdateService? updateService,
  IAppInstallerService? installerService,
}) => showDialog<void>(
  context: context,
  barrierDismissible: true,
  builder: (_) => InAppUpdateDialog(release: release, updateService: updateService, installerService: installerService),
);

/// Modal dialog for reviewing changelogs and downloading/installing GitHub APK releases.
class InAppUpdateDialog extends StatefulWidget {
  final GitHubReleaseModel release;
  final IAppUpdateService? updateService;
  final IAppInstallerService? installerService;

  const InAppUpdateDialog({super.key, required this.release, this.updateService, this.installerService});

  @override
  State<InAppUpdateDialog> createState() => _InAppUpdateDialogState();
}

class _InAppUpdateDialogState extends State<InAppUpdateDialog> {
  late final IAppUpdateService _updateService;
  late final IAppInstallerService _installerService;
  late ParsedChangelog _parsedNotes;
  List<String> _supportedAbis = const [];
  ApkAsset? _selectedAsset;

  bool _isDownloading = false;
  bool _isInstalling = false;
  bool _isCancelled = false;
  http.Client? _downloadClient;
  double _progressRatio = 0.0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedApkPath;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _updateService = widget.updateService ??
        (getIt.isRegistered<IAppUpdateService>() ? getIt<IAppUpdateService>() : AppUpdateService.instance);
    _installerService = widget.installerService ??
        (getIt.isRegistered<IAppInstallerService>() ? getIt<IAppInstallerService>() : AppInstallerService.instance);
    _selectedAsset = widget.release.selectAssetForAbis(const []);
    _initParsedNotes(widget.release.releaseNotes);
    _resolveSupportedAbis();
  }

  Future<void> _resolveSupportedAbis() async {
    final abis = await _updateService.getSupportedAbis();
    if (!mounted) return;
    setState(() {
      _supportedAbis = abis;
      _selectedAsset = widget.release.selectAssetForAbis(abis);
    });
  }

  void _initParsedNotes(String notes) {
    if (notes.length < 512) {
      _parsedNotes = ChangelogParser.parse(notes);
      return;
    }
    _parsedNotes = const ParsedChangelog(sections: []);
    ChangelogParser.parseAsync(notes).then((parsed) {
      if (mounted && widget.release.releaseNotes == notes) {
        setState(() => _parsedNotes = parsed);
      }
    });
  }

  @override
  void didUpdateWidget(covariant InAppUpdateDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.release.releaseNotes != widget.release.releaseNotes) {
      _initParsedNotes(widget.release.releaseNotes);
    }
    if (oldWidget.release != widget.release) {
      _selectedAsset = widget.release.selectAssetForAbis(_supportedAbis);
    }
  }

  @override
  void dispose() {
    _downloadClient?.close();
    super.dispose();
  }

  String _formatSize(int? bytes) =>
      (bytes == null || bytes <= 0) ? '' : '~${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  static String _sanitizeErrorMessage(dynamic error, AppLocalizations l10n) {
    if (error == null) return l10n.unknownDownloadError;
    final s = error is HttpException ? error.message : error.toString();
    final clean = s
        .replaceAll(RegExp(r',?\s*uri\s*=\s*https?://\S+', caseSensitive: false), '')
        .replaceAll(RegExp(r'https?://\S+'), '')
        .replaceAll(RegExp(r'\?[^ ]*AWSAccessKeyId[^ ]*', caseSensitive: false), '');
    final lower = s.toLowerCase();
    if (lower.contains('socketexception') || lower.contains('clientexception') ||
        lower.contains('connection') || lower.contains('timed out') || lower.contains('network')) {
      return l10n.networkDownloadError;
    }
    final trimmed = clean.replaceAll(RegExp(r'^Exception:\s*'), '').trim();
    if (trimmed.length < 8 || trimmed.length > 120) {
      return (lower.contains('403') || lower.contains('404'))
          ? l10n.githubFileNotFoundError
          : l10n.downloadFailedRetryError;
    }
    return trimmed;
  }

  void _cancelDownload() {
    _isCancelled = true;
    _downloadClient?.close();
    _downloadClient = null;
    final l10n = AppLocalizations.of(context);
    if (mounted) setState(() { _isDownloading = false; _errorMessage = l10n.downloadCancelledByUser; });
  }

  Future<void> _startUpdate() async {
    final asset = _selectedAsset ?? widget.release.selectAssetForAbis(_supportedAbis);
    if (asset == null || asset.downloadUrl.isEmpty) {
      await _installerService.openWebRelease(widget.release.htmlUrl);
      return;
    }
    _isCancelled = false;
    _downloadClient = http.Client();
    setState(() { _isDownloading = true; _errorMessage = null; _progressRatio = 0.0; });

    try {
      final apkFile = await _updateService.downloadApk(
        downloadUrl: asset.downloadUrl,
        versionTag: widget.release.tagName,
        client: _downloadClient,
        expectedSha256: asset.sha256,
        assetKey: asset.abiKey,
        onProgress: (ratio, rec, tot) {
          if (mounted && !_isCancelled) setState(() { _progressRatio = ratio; _receivedBytes = rec; _totalBytes = tot; });
        },
      );
      if (_isCancelled) return;
      _downloadedApkPath = apkFile.path;
      if (!mounted) return;
      setState(() { _isDownloading = false; _isInstalling = true; });
      final success = await _installerService.installApk(apkFile.path);
      if (!mounted) return;
      setState(() => _isInstalling = false);
      if (!success) setState(() => _errorMessage = AppLocalizations.of(context).nativeInstallLaunchError);
    } catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      setState(() { _isDownloading = false; _isInstalling = false; _errorMessage = _isCancelled ? l10n.downloadCancelledByUser : _sanitizeErrorMessage(e, l10n); });
    } finally {
      _downloadClient?.close();
      _downloadClient = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final release = widget.release;
    final selected = _selectedAsset;
    final sizeLabel = _formatSize(selected?.sizeBytes ?? release.apkSizeBytes);
    final hasNotes = _parsedNotes.hasContent || (_parsedNotes.binaryMeta?.hasAny ?? false);
    final canDownload = selected != null && selected.downloadUrl.isNotEmpty;
    final isBusy = _isDownloading || _isInstalling;

    return PopScope(
      canPop: !isBusy,
      child: AlertDialog(
        backgroundColor: AppColors.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: AppColors.border(context))),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.system_update_rounded, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.updateAvailableTitle, style: AppTypography.display(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(6)), child: Text(release.tagName, style: AppTypography.numeric(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white))),
                      if (selected != null) Container(key: const Key('update_abi_badge'), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.border(context))), child: Text(selected.displayAbi, style: AppTypography.numeric(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context)))),
                      if (sizeLabel.isNotEmpty) Text(sizeLabel, style: AppTypography.numeric(fontSize: 11, color: AppColors.textSecondary(context))),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Text(l10n.releaseNotesLabel, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context))),
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(maxHeight: 200),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.background(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border(context))),
                  child: SingleChildScrollView(child: hasNotes ? ChangelogSectionsView(parsed: _parsedNotes, compact: true) : Text(l10n.changelogNoNotes, style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(context)))),
                ),
                if (_isDownloading) ...[
                  const SizedBox(height: 14),
                  ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: _progressRatio > 0 ? _progressRatio : null, backgroundColor: AppColors.border(context), color: AppColors.primary, minHeight: 8)),
                  const SizedBox(height: 6),
                  Text(l10n.downloadingProgress((_progressRatio * 100).toInt().toString(), (_receivedBytes / (1024 * 1024)).toStringAsFixed(1), _totalBytes > 0 ? (_totalBytes / (1024 * 1024)).toStringAsFixed(1) : '?'), style: AppTypography.numeric(fontSize: 11, color: AppColors.textSecondary(context))),
                ],
                if (_isInstalling) ...[
                  const SizedBox(height: 12),
                  Row(children: [const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)), const SizedBox(width: 8), Expanded(child: Text(l10n.launchingInstaller, style: AppTypography.body(fontSize: 12)))]),
                ],
                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(_errorMessage!, style: AppTypography.body(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600)),
                  if (_downloadedApkPath != null) ...[
                    const SizedBox(height: 6),
                    TextButton.icon(onPressed: () => _installerService.installApk(_downloadedApkPath!), icon: const Icon(Icons.install_mobile, size: 16), label: Text(l10n.retryNativeInstallAction)),
                  ],
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (_isDownloading)
            TextButton.icon(key: const Key('cancel_download_button'), onPressed: _cancelDownload, icon: const Icon(Icons.close_rounded, size: 16), label: Text(l10n.cancelDownloadAction, style: AppTypography.body(color: AppColors.primary))),
          if (!isBusy)
            TextButton(key: const Key('later_button'), onPressed: () => Navigator.of(context).pop(), child: Text(l10n.laterAction, style: AppTypography.body(color: AppColors.textSecondary(context)))),
          TextButton(onPressed: () => _installerService.openWebRelease(release.htmlUrl), child: Text(l10n.viewOnGithubAction, style: AppTypography.body(color: AppColors.textSecondary(context)))),
          if (!isBusy)
            ElevatedButton(
              key: const Key('start_in_app_update_button'),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              onPressed: _startUpdate,
              child: Text(canDownload ? l10n.updateNowAction : l10n.openInBrowserAction, style: AppTypography.body(fontWeight: FontWeight.bold)),
            ),
        ],
      ),
    );
  }
}
