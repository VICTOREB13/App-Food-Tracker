import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

class UsdaApiKeyCard extends StatefulWidget {
  final String? currentApiKey;
  final ValueChanged<String> onSaveApiKey;
  final bool embedded;

  const UsdaApiKeyCard({
    super.key,
    required this.currentApiKey,
    required this.onSaveApiKey,
    this.embedded = false,
  });

  @override
  State<UsdaApiKeyCard> createState() => _UsdaApiKeyCardState();
}

class _UsdaApiKeyCardState extends State<UsdaApiKeyCard> {
  late final TextEditingController _controller;
  bool _obscureText = true;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentApiKey ?? '');
  }

  @override
  void didUpdateWidget(covariant UsdaApiKeyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentApiKey != widget.currentApiKey) {
      _controller.text = widget.currentApiKey ?? '';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && mounted) {
      setState(() {
        _controller.text = data!.text!.trim();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasKey = widget.currentApiKey != null && widget.currentApiKey!.trim().isNotEmpty;

    final primaryFg = AppColors.textForAccent(context, AppColors.primary);
    final statusAccent = hasKey ? AppColors.protein : AppColors.carbs;
    final statusFg = AppColors.textForAccent(context, statusAccent);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.dataset_outlined, size: 20, color: primaryFg),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l10n.usdaApiKeyHeader,
                    style: AppTypography.body(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                hasKey ? l10n.statusConfigured : l10n.statusOptional,
                style: AppTypography.body(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: statusFg,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          l10n.usdaApiKeyNotice,
          style: AppTypography.body(
            fontSize: 12,
            color: AppColors.textSecondary(context),
            height: 1.35,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _controller,
          obscureText: _obscureText,
          style: AppTypography.body(fontSize: 13),
          decoration: InputDecoration(
            hintText: l10n.usdaApiKeyHint,
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.content_paste_outlined, size: 18),
                  tooltip: l10n.pasteFromClipboardTooltip,
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  color: AppColors.textMuted(context),
                  onPressed: _pasteFromClipboard,
                ),
                IconButton(
                  icon: Icon(
                    _obscureText ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    size: 18,
                    color: AppColors.textMuted(context),
                  ),
                  tooltip: _obscureText ? l10n.showKeyTooltip : l10n.hideKeyTooltip,
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: () => setState(() => _obscureText = !_obscureText),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (hasKey)
              OutlinedButton(
                onPressed: () {
                  _controller.clear();
                  widget.onSaveApiKey('');
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryFg,
                  side: BorderSide(color: primaryFg),
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(l10n.delete, style: AppTypography.body(fontWeight: FontWeight.w600)),
              ),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: () => widget.onSaveApiKey(_controller.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryFill,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(48, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.check, size: 16),
              label: Text(l10n.saveKeyAction, style: AppTypography.body(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ],
    );
    return widget.embedded ? Padding(padding: const EdgeInsets.all(16), child: content) : VeCard(child: content);
  }
}
