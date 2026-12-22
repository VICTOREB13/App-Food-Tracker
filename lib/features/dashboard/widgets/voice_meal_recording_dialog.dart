import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

typedef VoiceVisionFactory = GeminiVisionService Function({
  required String apiKey,
  required String modelName,
  String? masterPrompt,
});

Future<void> showVoiceMealRecordingDialog(
  BuildContext context, {
  GeminiVisionService? visionService,
  VoiceVisionFactory? visionFactory,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _VoiceMealRecordingDialog(
      visionService: visionService,
      visionFactory: visionFactory,
    ),
  );
}

class _VoiceMealRecordingDialog extends StatefulWidget {
  final GeminiVisionService? visionService;
  final VoiceVisionFactory? visionFactory;
  const _VoiceMealRecordingDialog({this.visionService, this.visionFactory});

  @override
  State<_VoiceMealRecordingDialog> createState() => _VoiceMealRecordingDialogState();
}

class _VoiceMealRecordingDialogState extends State<_VoiceMealRecordingDialog> {
  final TextEditingController _textCtrl = TextEditingController();
  bool _isRecording = false;
  bool _isProcessing = false;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  void _toggleRecording() {
    setState(() {
      _isRecording = !_isRecording;
    });
    if (_isRecording) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).listeningTapToStop),
          duration: const Duration(seconds: 2),
          backgroundColor: AppColors.primary,
        ),
      );
    }
  }

  Future<void> _processAudioOrText() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;

    final l10n = AppLocalizations.of(context);
    final effectiveLanguage = SettingsProfileController.instance.currentLocale?.languageCode ??
        Localizations.maybeLocaleOf(context)?.languageCode ??
        'es';
    setState(() => _isProcessing = true);
    try {
      final storage = SecureStorageService.instance;
      final apiKey = await storage.getGeminiApiKey();
      if (apiKey == null || apiKey.trim().isEmpty) {
        throw Exception(l10n.voiceApiKeyMissingError);
      }

      final selectedModel = await storage.getSelectedGeminiModel();
      final masterPrompt = await storage.getMasterPrompt();
      final thinkingLevel = await storage.getThinkingLevel();
      final maxOutputTokens = await storage.getMaxOutputTokens();
      String? pantryCtx;
      try {
        final raw = await DatabaseService.instance.pantryDao.getPantryPromptContext();
        if (raw.trim().isNotEmpty) pantryCtx = raw;
      } catch (_) {}

      final effectiveModel = (selectedModel != null && selectedModel.trim().isNotEmpty)
          ? selectedModel.trim()
          : GeminiVisionService.defaultModel;
      final service = widget.visionService ??
          (widget.visionFactory != null
              ? widget.visionFactory!(apiKey: apiKey, modelName: effectiveModel, masterPrompt: masterPrompt)
              : GeminiVisionService(
                  apiKey: apiKey,
                  modelName: effectiveModel,
                  masterPrompt: masterPrompt,
                ));
      final analysis = await service.analyzeMealText(
        textPrompt: text,
        pantryContext: pantryCtx,
        thinkingLevel: thinkingLevel,
        maxOutputTokens: maxOutputTokens,
        language: effectiveLanguage,
      );

      final mealDate = MealController.instance.selectedDate;
      final baseMeal = Meal(
        name: analysis.dishName,
        mealType: ImageProcessingService.inferMealTypeByTime(mealDate),
        date: mealDate,
        calories: analysis.totalCalories,
        protein: analysis.totalProtein,
        carbs: analysis.totalCarbs,
        fat: analysis.totalFat,
        notes: '${l10n.voiceDictation}: "$text"',
        items: analysis.items,
        aiBreakdownJson: json.encode(analysis.toMap()),
      );
      final meal = analysis.items.isNotEmpty ? baseMeal.recalculateFromItems(analysis.items) : baseMeal;

      await MealController.instance.addMeal(meal);

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.voiceMealAddedSuccess(meal.name)),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.genericError('$e')), backgroundColor: AppColors.primary),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: AppColors.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.border(context)),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.mic_none_rounded, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Text(
            l10n.voiceDictationTitle,
            style: AppTypography.display(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.voiceDictationInstruction,
                style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(context), height: 1.3),
              ),
              const SizedBox(height: 20),
              GestureDetector(
                onTap: _toggleRecording,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: _isRecording ? AppColors.primary : AppColors.surfaceSubtle(context),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _isRecording ? AppColors.primary : AppColors.border(context),
                      width: 2,
                    ),
                    boxShadow: _isRecording
                        ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.4), blurRadius: 16, spreadRadius: 4)]
                        : null,
                  ),
                  child: Icon(
                    _isRecording ? Icons.mic : Icons.mic_none,
                    color: _isRecording ? Colors.white : AppColors.primary,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _isRecording ? l10n.listeningTapToStop : l10n.tapToDictate,
                style: AppTypography.body(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _isRecording ? AppColors.primary : AppColors.textMuted(context),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _textCtrl,
                maxLines: 3,
                style: AppTypography.body(fontSize: 13),
                decoration: InputDecoration(
                  hintText: l10n.typeDirectlyHint,
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel, style: AppTypography.body(color: AppColors.textSecondary(context))),
        ),
        ElevatedButton(
          onPressed: _isProcessing ? null : _processAudioOrText,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: _isProcessing
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(l10n.analyzeWithAi, style: AppTypography.body(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
