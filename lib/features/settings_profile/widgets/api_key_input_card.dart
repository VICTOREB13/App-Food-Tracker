import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

class ApiKeyInputCard extends StatefulWidget {
  final String? currentApiKey;
  final ValueChanged<String> onSaveApiKey;
  final bool embedded;

  const ApiKeyInputCard({
    super.key,
    required this.currentApiKey,
    required this.onSaveApiKey,
    this.embedded = false,
  });

  @override
  State<ApiKeyInputCard> createState() => _ApiKeyInputCardState();
}

class _ApiKeyInputCardState extends State<ApiKeyInputCard> {
  late final TextEditingController _controller;
  bool _obscureText = true;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentApiKey ?? '');
  }

  @override
  void didUpdateWidget(covariant ApiKeyInputCard oldWidget) {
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasKey = widget.currentApiKey != null && widget.currentApiKey!.isNotEmpty;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          Row(
            children: [
              const Icon(Icons.key_outlined, size: 20, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.geminiApiKeyHeader,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: hasKey
                      ? AppColors.protein.withValues(alpha: 0.15)
                      : AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  hasKey ? l10n.statusConfigured : l10n.statusNotConfigured,
                  style: AppTypography.body(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: hasKey ? AppColors.protein : AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.geminiApiKeyNotice,
            textAlign: TextAlign.justify,
            style: AppTypography.body(
              fontSize: 12,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            obscureText: _obscureText,
            style: AppTypography.body(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'AIzaSy...',
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureText ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 18,
                  color: AppColors.textMuted(context),
                ),
                onPressed: () => setState(() => _obscureText = !_obscureText),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (hasKey)
                  OutlinedButton(
                    onPressed: () {
                      _controller.clear();
                      widget.onSaveApiKey('');
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textForAccent(context, AppColors.primary),
                      side: BorderSide(color: AppColors.textForAccent(context, AppColors.primary)),
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(l10n.delete, style: AppTypography.body(fontWeight: FontWeight.w600)),
                  ),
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
          ),
        ],
      );
    return widget.embedded ? Padding(padding: const EdgeInsets.all(16), child: content) : VeCard(child: content);
  }
}
