import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Opens a full-screen interactive inspection view of one or more meal photographs.
void showFoodImageViewer(
  BuildContext context, {
  required String imagePath,
  List<String>? imagePaths,
  int initialIndex = 0,
  String? dishName,
}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => FoodImageViewerScreen(
        imagePath: imagePath,
        imagePaths: imagePaths,
        initialIndex: initialIndex,
        dishName: dishName,
      ),
    ),
  );
}

class FoodImageViewerScreen extends StatefulWidget {
  final String imagePath;
  final List<String>? imagePaths;
  final int initialIndex;
  final String? dishName;

  const FoodImageViewerScreen({
    super.key,
    required this.imagePath,
    this.imagePaths,
    this.initialIndex = 0,
    this.dishName,
  });

  @override
  State<FoodImageViewerScreen> createState() => _FoodImageViewerScreenState();
}

class _FoodImageViewerScreenState extends State<FoodImageViewerScreen> {
  late List<String> _paths;
  late int _currentIndex;
  PageController? _pageController;
  late final List<TransformationController> _txControllers;
  TapDownDetails? _doubleTapDetails;
  bool _isZoomed = false;

  @override
  void initState() {
    super.initState();
    _paths = _resolvePaths();
    _currentIndex = _paths.isEmpty ? 0 : widget.initialIndex.clamp(0, _paths.length - 1);
    _txControllers = List.generate(_paths.isEmpty ? 1 : _paths.length, (_) => TransformationController());
    if (_paths.length >= 2) {
      _pageController = PageController(initialPage: _currentIndex);
    }
  }

  @override
  void dispose() {
    _pageController?.dispose();
    for (final c in _txControllers) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _resolvePaths() {
    final source = (widget.imagePaths != null && widget.imagePaths!.isNotEmpty)
        ? widget.imagePaths!
        : [widget.imagePath];
    final seen = <String>{};
    final result = <String>[];
    for (final raw in source) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) result.add(trimmed);
    }
    return result;
  }

  void _syncZoom(TransformationController controller) {
    final zoomed = controller.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _isZoomed && mounted) setState(() => _isZoomed = zoomed);
  }

  void _onPageChanged(int index) {
    final prev = _txControllers[_currentIndex];
    if (prev.value.getMaxScaleOnAxis() != 1.0) prev.value = Matrix4.identity();
    if (index != _currentIndex || _isZoomed) setState(() { _currentIndex = index; _isZoomed = false; });
  }

  void _handleDoubleTap(TransformationController controller) {
    if (controller.value.getMaxScaleOnAxis() > 1.01) { controller.value = Matrix4.identity(); _syncZoom(controller); return; }
    final pos = _doubleTapDetails?.localPosition ?? Offset.zero;
    const scale = 2.5;
    controller.value = Matrix4.identity()..setEntry(0, 0, scale)..setEntry(1, 1, scale)..setEntry(0, 3, -pos.dx * (scale - 1))..setEntry(1, 3, -pos.dy * (scale - 1));
    _syncZoom(controller);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasMulti = _paths.length >= 2;
    final displayName = (widget.dishName != null && widget.dishName!.trim().isNotEmpty)
        ? widget.dishName!.trim()
        : l10n.inspectDishTitle;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: _paths.isEmpty
                  ? _buildErrorWidget(context)
                  : hasMulti
                      ? PageView.builder(
                          controller: _pageController,
                          physics: _isZoomed ? const NeverScrollableScrollPhysics() : null,
                          itemCount: _paths.length,
                          onPageChanged: _onPageChanged,
                          itemBuilder: (_, index) => _buildZoomableImage(
                            context,
                            _paths[index],
                            controller: _txControllers[index],
                            panEnabled: _isZoomed,
                          ),
                        )
                      : _buildZoomableImage(context, _paths.first, controller: _txControllers.first),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black.withValues(alpha: 0.8), Colors.transparent],
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 26),
                      tooltip: l10n.closeAction,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l10n.inspectMeal,
                            style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w500, color: Colors.white70, letterSpacing: 0.5)),
                          Text(displayName, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: AppTypography.display(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
                        ],
                      ),
                    ),
                    if (hasMulti)
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                        ),
                        child: Text('${_currentIndex + 1} / ${_paths.length}',
                          style: AppTypography.numeric(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: 20,
              left: 16,
              right: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasMulti) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _paths.length; i++)
                          Container(
                            width: i == _currentIndex ? 16 : 6,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: i == _currentIndex ? Colors.white : Colors.white.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.pinch_outlined, color: Colors.white70, size: 16),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            l10n.pinchToZoomHint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildZoomableImage(
    BuildContext context,
    String path, {
    required TransformationController controller,
    bool panEnabled = true,
  }) {
    return GestureDetector(
      onDoubleTapDown: (details) => _doubleTapDetails = details,
      onDoubleTap: () => _handleDoubleTap(controller),
      child: InteractiveViewer(
        transformationController: controller,
        panEnabled: panEnabled,
        minScale: 1.0,
        maxScale: 5.0,
        clipBehavior: Clip.none,
        onInteractionUpdate: (_) => _syncZoom(controller),
        onInteractionEnd: (_) => _syncZoom(controller),
        child: Center(
          child: Hero(
            tag: 'meal_image_inspect_$path',
            child: Image.file(
              File(path),
              cacheWidth: 1600,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => _buildErrorWidget(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorWidget(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.broken_image_outlined, size: 54, color: Colors.white54),
          const SizedBox(height: 12),
          Text(l10n.failedToLoadImageError, style: AppTypography.body(color: Colors.white70, fontSize: 14)),
        ],
      ),
    );
  }
}
