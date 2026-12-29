import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/constants/app_constants.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/app_installer_service_interface.dart';
import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/core/services/platform/app_installer_service.dart';
import 'package:food_tracker/core/services/platform/app_update_service.dart';
import 'package:food_tracker/core/services/platform/changelog_parser.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_app_bar.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'widgets/changelog_timeline_tile.dart';
import 'widgets/in_app_update_dialog.dart';

/// Full-screen vertical timeline of published GitHub Releases and parsed notes.
class ChangelogTimelineView extends StatefulWidget {
  final String currentVersion;
  final IAppUpdateService? updateService;
  final IAppInstallerService? installerService;

  const ChangelogTimelineView({
    super.key,
    this.currentVersion = AppConstants.appVersion,
    this.updateService,
    this.installerService,
  });

  @override
  State<ChangelogTimelineView> createState() => _ChangelogTimelineViewState();
}

class _ChangelogTimelineViewState extends State<ChangelogTimelineView> {
  late final IAppUpdateService _updateService;
  late final IAppInstallerService _installerService;

  List<GitHubReleaseModel> _releases = const [];
  final Map<String, ParsedChangelog> _parsedCache = {};
  final Set<String> _expandedTags = {};
  bool _isLoading = true;
  bool _stableOnly = false;
  bool _showOfflineNotice = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _updateService = widget.updateService ??
        resolveService<IAppUpdateService>(() => AppUpdateService.instance);
    _installerService = widget.installerService ??
        resolveService<IAppInstallerService>(() => AppInstallerService.instance);
    _loadReleases();
  }

  Future<void> _loadReleases({bool forceRefresh = false}) async {
    if (_releases.isEmpty && (!_isLoading || _errorMessage != null)) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final fetched = await _updateService.fetchReleases(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _releases = fetched;
        _parsedCache.clear();
        _isLoading = false;
        _errorMessage = null;
        _showOfflineNotice = false;
        if (_expandedTags.isEmpty && fetched.isNotEmpty) _expandedTags.add(fetched.first.tagName);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (_releases.isNotEmpty) {
          _showOfflineNotice = true;
        } else {
          _errorMessage = e.toString();
        }
      });
    }
  }

  ParsedChangelog _parsedFor(GitHubReleaseModel release) => _parsedCache.putIfAbsent(
        '${release.tagName}:${release.releaseNotes.hashCode}',
        () => ChangelogParser.parse(release.releaseNotes),
      );

  static String _norm(String raw) {
    var clean = raw.trim().toLowerCase();
    if (clean.startsWith('v')) clean = clean.substring(1).trim();
    final plus = clean.indexOf('+');
    return plus != -1 ? clean.substring(0, plus).trim() : clean;
  }

  void _toggleExpanded(String tag) => setState(() {
        if (!_expandedTags.remove(tag)) _expandedTags.add(tag);
      });

  List<GitHubReleaseModel> get _visibleReleases =>
      _stableOnly ? _releases.where((r) => !r.isPrerelease).toList(growable: false) : _releases;

  Widget _buildError(BuildContext context, AppLocalizations l10n) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 40, color: AppColors.textForAccent(context, AppColors.primary)),
              const SizedBox(height: 12),
              Text(
                l10n.changelogLoadError,
                textAlign: TextAlign.center,
                style: AppTypography.body(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context)),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                key: const Key('changelog_retry_button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryFill,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _loadReleases(forceRefresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l10n.changelogRetryAction),
              ),
            ],
          ),
        ),
      );

  Widget _buildEmpty(BuildContext context, AppLocalizations l10n) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 60),
          Icon(Icons.history_toggle_off_rounded, size: 40, color: AppColors.textMuted(context)),
          const SizedBox(height: 12),
          Text(
            l10n.changelogEmptyTitle,
            textAlign: TextAlign.center,
            style: AppTypography.body(fontSize: 14, color: AppColors.textSecondary(context)),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final visible = _visibleReleases;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 24;

    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: VeAppBar(
        title: l10n.changelogTimelineTitle,
        subtitle: l10n.changelogTimelineSubtitle,
        showVeBadge: false,
      ),
      body: _isLoading && _releases.isEmpty
          ? const Center(child: VeLoadingRing(size: 38))
          : _errorMessage != null && _releases.isEmpty
              ? _buildError(context, l10n)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            key: const Key('filter_all_releases'),
                            label: Text(l10n.changelogFilterAll),
                            selected: !_stableOnly,
                            onSelected: (_) => setState(() => _stableOnly = false),
                          ),
                          ChoiceChip(
                            key: const Key('filter_stable_releases'),
                            label: Text(l10n.changelogFilterStable),
                            selected: _stableOnly,
                            onSelected: (_) => setState(() => _stableOnly = true),
                          ),
                        ],
                      ),
                    ),
                    if (_showOfflineNotice)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                        child: Text(l10n.changelogOfflineNotice, style: AppTypography.body(fontSize: 11.5, color: AppColors.textSecondary(context))),
                      ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () => _loadReleases(forceRefresh: true),
                        child: visible.isEmpty
                            ? _buildEmpty(context, l10n)
                            : ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPad),
                                itemCount: visible.length,
                                itemBuilder: (context, index) {
                                  final release = visible[index];
                                  final isCurrent = _norm(widget.currentVersion) == _norm(release.tagName);
                                  final isNewer = !isCurrent && _updateService.isUpdateAvailable(widget.currentVersion, release.tagName);
                                  return ChangelogTimelineTile(
                                    release: release,
                                    parsed: _parsedFor(release),
                                    isCurrentVersion: isCurrent,
                                    isNewer: isNewer,
                                    isExpanded: _expandedTags.contains(release.tagName),
                                    isFirst: index == 0,
                                    isLast: index == visible.length - 1,
                                    onToggle: () => _toggleExpanded(release.tagName),
                                    onInstall: () => showInAppUpdateDialog(
                                      context,
                                      release: release,
                                      updateService: _updateService,
                                      installerService: _installerService,
                                    ),
                                    onOpenGitHub: () => _installerService.openWebRelease(release.htmlUrl),
                                  );
                                },
                              ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
