import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/models/gemini_model_info.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Multi-provider BYOK selector card for Google Gemini and OpenAI-compatible services.
class AiProviderSelectorCard extends StatefulWidget {
  final AiInferenceProvider activeProvider;
  final String? apiKey;
  final String selectedModel;
  final List<GeminiModelInfo> models;
  final bool isLoadingModels;
  final bool isOnlineModels;
  final bool embedded;
  final ValueChanged<AiInferenceProvider> onSelectProvider;
  final ValueChanged<String> onSaveApiKey;
  final ValueChanged<String> onSelectModel;
  final VoidCallback onRefreshModels;

  const AiProviderSelectorCard({
    super.key,
    required this.activeProvider,
    required this.apiKey,
    required this.selectedModel,
    required this.models,
    this.isLoadingModels = false,
    this.isOnlineModels = false,
    this.embedded = false,
    required this.onSelectProvider,
    required this.onSaveApiKey,
    required this.onSelectModel,
    required this.onRefreshModels,
  });

  @override
  State<AiProviderSelectorCard> createState() => _AiProviderSelectorCardState();
}

class _AiProviderSelectorCardState extends State<AiProviderSelectorCard> {
  late final TextEditingController _keyController;
  bool _obscureText = true;

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController(text: widget.apiKey ?? '');
  }

  @override
  void didUpdateWidget(covariant AiProviderSelectorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeProvider != widget.activeProvider) {
      _keyController.text = widget.apiKey ?? '';
      _obscureText = true;
    } else if (oldWidget.apiKey != widget.apiKey) {
      _keyController.text = widget.apiKey ?? '';
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _showModelPicker(BuildContext context, AppLocalizations l10n) async {
    final options = widget.models.isNotEmpty
        ? widget.models
        : [GeminiModelInfo(name: widget.selectedModel, displayName: widget.selectedModel, description: '', isRecommended: true)];
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${widget.activeProvider.displayName} · ${l10n.providerModelLabel}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.display(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary(sheetCtx)))),
              IconButton(icon: const Icon(Icons.close, size: 20), onPressed: () => Navigator.of(sheetCtx).pop()),
            ]),
            const SizedBox(height: 8),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: options.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final m = options[i];
                  final isSel = m.name == widget.selectedModel;
                  return ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: isSel ? AppColors.aiAccent : AppColors.border(ctx))),
                    tileColor: isSel ? AppColors.aiSurface(ctx) : AppColors.surfaceSubtle(ctx),
                    title: Text(m.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.display(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary(ctx))),
                    subtitle: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.mono(fontSize: 11, color: AppColors.textSecondary(ctx))),
                    trailing: isSel ? Icon(Icons.check, color: AppColors.textForAccent(ctx, AppColors.aiAccent)) : null,
                    onTap: () => Navigator.of(sheetCtx).pop(m.name),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
    if (picked != null && picked.isNotEmpty) widget.onSelectModel(picked);
  }

  Widget _buildOpenAiControls(BuildContext context, AppLocalizations l10n, bool hasKey, Color dangerFg, String modelLabel) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        TextField(
          controller: _keyController,
          obscureText: _obscureText,
          style: AppTypography.body(fontSize: 13),
          decoration: InputDecoration(
            hintText: l10n.providerApiKeyHint,
            suffixIcon: IconButton(
              tooltip: _obscureText ? l10n.showKeyTooltip : l10n.hideKeyTooltip,
              icon: Icon(_obscureText ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18, color: AppColors.textMuted(context)),
              onPressed: () => setState(() => _obscureText = !_obscureText),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
            if (hasKey)
              OutlinedButton(
                onPressed: () { _keyController.clear(); widget.onSaveApiKey(''); },
                style: OutlinedButton.styleFrom(foregroundColor: dangerFg, side: BorderSide(color: dangerFg), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                child: Text(l10n.providerDeleteKeyAction, style: AppTypography.body(fontWeight: FontWeight.w600)),
              ),
            ElevatedButton.icon(
              onPressed: () => widget.onSaveApiKey(_keyController.text.trim()),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
              icon: const Icon(Icons.check, size: 16),
              label: Text(l10n.providerSaveKeyAction, style: AppTypography.body(fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Text(l10n.providerModelLabel, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary(context))),
          const SizedBox(width: 8),
          Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: widget.isOnlineModels ? AppColors.protein : AppColors.carbs)),
          const SizedBox(width: 6),
          Expanded(child: Text(widget.isOnlineModels ? l10n.providerOnlineModelsNote : l10n.providerOfflineModelsNote, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, color: AppColors.textMuted(context)))),
          if (widget.isLoadingModels)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else
            IconButton(icon: const Icon(Icons.refresh, size: 18), tooltip: l10n.providerRefreshModelsTooltip, padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: widget.onRefreshModels),
        ]),
        const SizedBox(height: 6),
        InkWell(
          onTap: () => _showModelPicker(context, l10n),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border(context))),
            child: Row(children: [
              Expanded(child: Text(modelLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context)))),
              Icon(Icons.unfold_more, size: 18, color: AppColors.textMuted(context)),
            ]),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isGemini = widget.activeProvider == AiInferenceProvider.gemini;
    final hasKey = widget.apiKey != null && widget.apiKey!.trim().isNotEmpty;
    final aiFg = AppColors.textForAccent(context, AppColors.aiAccent);
    final dangerFg = AppColors.textForAccent(context, AppColors.primary);
    final matching = widget.models.where((m) => m.name == widget.selectedModel);
    final modelLabel = matching.isNotEmpty ? matching.first.displayName : widget.selectedModel;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          Row(children: [
            Icon(Icons.hub_outlined, size: 20, color: aiFg),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l10n.aiProviderHeader, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppColors.textSecondary(context))),
                Text(l10n.aiProviderSubtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 12, color: AppColors.textMuted(context))),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AiInferenceProvider.values.map((provider) {
              final selected = provider == widget.activeProvider;
              return ChoiceChip(
                label: Text(provider.displayName, style: AppTypography.body(fontSize: 12, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? AppColors.aiText(context) : AppColors.textSecondary(context))),
                selected: selected,
                showCheckmark: false,
                selectedColor: AppColors.aiSurface(context),
                backgroundColor: AppColors.surfaceSubtle(context),
                side: BorderSide(color: selected ? AppColors.aiBorder(context) : AppColors.border(context)),
                onSelected: (_) => widget.onSelectProvider(provider),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isGemini ? AppColors.aiSurface(context) : AppColors.surfaceSubtle(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: isGemini ? AppColors.aiBorder(context) : AppColors.border(context)),
            ),
            child: Row(children: [
              Icon(isGemini ? Icons.verified_outlined : Icons.info_outline, size: 16, color: isGemini ? aiFg : AppColors.textSecondary(context)),
              const SizedBox(width: 8),
              Expanded(child: Text(isGemini ? l10n.providerGeminiActiveNote : l10n.providerNoDecisionGateNote, style: AppTypography.body(fontSize: 11, color: isGemini ? AppColors.aiText(context) : AppColors.textSecondary(context)))),
            ]),
          ),
          if (!isGemini) _buildOpenAiControls(context, l10n, hasKey, dangerFg, modelLabel),
        ],
      );
    return widget.embedded ? Padding(padding: const EdgeInsets.all(16), child: content) : VeCard(child: content);
  }
}
