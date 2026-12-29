import 'dart:async';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_bottom_sheet_scaffold.dart';
import 'package:food_tracker/features/dashboard/services/speech_recognition_service.dart';
import 'package:food_tracker/features/dashboard/services/voice_audio_recorder_service.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/local_speech_meal_saver.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/voice_meal_analyzer.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/wavelogs_sheet_sections.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/wavelogs_voice_session.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/core/services/media/image_processing_service.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

export 'voice_meal_analyzer.dart' show VoiceVisionFactory;

Future<void> showWavelogsBottomSheet(
  BuildContext context, {
  IVisionModelProvider? visionService,
  VoiceVisionFactory? visionFactory,
  IVoiceAudioRecorder? recorder,
  ISpeechRecognitionService? speechService,
}) {
  return showModalBottomSheet<void>(
    context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
    builder: (_) => WavelogsBottomSheet(
      visionService: visionService, visionFactory: visionFactory,
      recorder: recorder, speechService: speechService,
    ),
  );
}

class WavelogsBottomSheet extends StatefulWidget {
  final IVisionModelProvider? visionService;
  final VoiceVisionFactory? visionFactory;
  final IVoiceAudioRecorder? recorder;
  final ISpeechRecognitionService? speechService;

  const WavelogsBottomSheet({super.key, this.visionService, this.visionFactory, this.recorder, this.speechService});

  @override
  State<WavelogsBottomSheet> createState() => _WavelogsBottomSheetState();
}

class _WavelogsBottomSheetState extends State<WavelogsBottomSheet> {
  static const int _barCount = 28;

  final TextEditingController _textCtrl = TextEditingController();
  late final WavelogsVoiceSession _session;
  StreamSubscription<double>? _amplitudeSub;
  StreamSubscription<Duration>? _elapsedSub;
  late String _selectedMealType;
  final List<double> _samples = List<double>.filled(_barCount, 0.08, growable: true);
  late final ValueNotifier<List<double>> _samplesNotifier = ValueNotifier<List<double>>(List<double>.of(_samples));
  late final ValueNotifier<Duration> _elapsedNotifier = ValueNotifier<Duration>(Duration.zero);
  int _lastElapsedSecond = -1;
  Uint8List? _recordedAudioBytes;
  bool _isRecording = false;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    final recorder = widget.recorder ?? PlatformChannelVoiceRecorder();
    final speechService = widget.speechService ?? SpeechRecognitionService();
    _session = WavelogsVoiceSession(
      recorder: recorder,
      speechService: speechService,
      preferSpeechToText: widget.recorder == null,
    );
    _session.attachTranscriptListener(_applyTranscript);
    _selectedMealType = ImageProcessingService.inferMealTypeByTime(
      resolveService<FoodEntryController>(() => FoodEntryController.instance).selectedDate,
    );
    _isRecording = _session.isActive;
    _amplitudeSub = recorder.amplitudeStream.listen(_onAmplitude);
    _elapsedSub = recorder.elapsedStream.listen(_onElapsed);
  }

  @override
  void dispose() {
    _amplitudeSub?.cancel(); _elapsedSub?.cancel();
    _samplesNotifier.dispose(); _elapsedNotifier.dispose();
    _session.dispose(); _textCtrl.dispose();
    super.dispose();
  }

  void _applyTranscript(String text) {
    if (!mounted) return;
    _textCtrl.text = text;
    _textCtrl.selection = TextSelection.collapsed(offset: text.length);
  }

  void _onAmplitude(double sample) {
    if (!mounted) return;
    _samples.removeAt(0);
    _samples.add(sample.clamp(0.0, 1.0));
    _samplesNotifier.value = List<double>.of(_samples);
  }

  void _onElapsed(Duration duration) {
    if (!mounted) return;
    if (duration.inSeconds != _lastElapsedSecond) {
      _lastElapsedSecond = duration.inSeconds;
      _elapsedNotifier.value = duration;
    }
  }

  String _formatElapsed(Duration d) {
    final mins = d.inMinutes.toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String _currentLanguage() =>
      resolveService<SettingsProfileController>(() => SettingsProfileController.instance).currentLocale?.languageCode ??
      Localizations.maybeLocaleOf(context)?.languageCode ??
      AppLocalizations.of(context).localeName.split('_').first;

  Future<void> _toggleRecording() async {
    if (_isProcessing) return;
    if (_session.isActive) {
      final bytes = await _session.stop();
      if (mounted) {
        setState(() {
          _isRecording = _session.isActive;
          _recordedAudioBytes = (bytes != null && bytes.isNotEmpty) ? bytes : null;
        });
      }
      return;
    }
    _recordedAudioBytes = null;
    final started = await _session.start(
      language: _currentLanguage(),
      onFinalTranscript: _applyTranscript,
      onStateChanged: () {
        if (mounted) setState(() => _isRecording = _session.isActive);
      },
    );
    if (mounted) setState(() => _isRecording = started && _session.isActive);
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.primaryFill : null,
      ),
    );
  }

  Future<void> _processAudioOrText() async {
    if (_session.isActive) {
      final bytes = await _session.stop();
      if (bytes != null && bytes.isNotEmpty) _recordedAudioBytes = bytes;
      if (mounted) setState(() => _isRecording = _session.isActive);
    }
    final text = _textCtrl.text.trim();
    final audioBytes = _recordedAudioBytes;
    final hasAudio = audioBytes != null && audioBytes.isNotEmpty;
    if ((text.isEmpty && !hasAudio) || !mounted) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _isProcessing = true);
    try {
      if (!hasAudio && text.isNotEmpty) {
        final localMeal = await LocalSpeechMealSaver.tryParseAndSave(
          transcript: text,
          mealType: _selectedMealType,
          voiceDictationLabel: l10n.voiceDictation,
        );
        if (localMeal != null && mounted) {
          Navigator.of(context).pop();
          _showSnack('${l10n.wavelogsLocalParsedNotice}: ${localMeal.name}');
          return;
        }
      }
      final meal = await VoiceMealAnalyzer.analyzeAndSave(
        text: text,
        mealType: _selectedMealType,
        effectiveLanguage: _currentLanguage(),
        voiceDictationLabel: l10n.voiceDictation,
        missingApiKeyMessage: l10n.voiceApiKeyMissingError,
        audioBytes: audioBytes,
        audioMimeType: 'audio/m4a',
        visionService: widget.visionService,
        visionFactory: widget.visionFactory,
      );
      _recordedAudioBytes = null;
      if (mounted) {
        Navigator.of(context).pop();
        _showSnack(l10n.voiceMealAddedSuccess(meal.name));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        _showSnack(l10n.genericError('$e'), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final statusText = _isRecording ? l10n.wavelogsRecordingStatus : l10n.wavelogsReadyStatus;
    final aiText = AppColors.aiText(context);

    return VeBottomSheetScaffold(
      title: l10n.wavelogsTitle,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: AppColors.aiSurface(context), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.aiBorder(context))),
        child: Icon(Icons.mic_none, color: aiText, size: 20),
      ),
      onClose: () => Navigator.of(context).pop(),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RepaintBoundary(
                    child: WavelogsWaveformCard(
                      statusText: statusText,
                      elapsedListenable: _elapsedNotifier,
                      elapsedFormatter: _formatElapsed,
                      isRecording: _isRecording,
                      samplesListenable: _samplesNotifier,
                      fallbackNotice: (_session.recorder.supportsNativeCapture || _session.isListeningStt)
                          ? null
                          : l10n.wavelogsDictationFallbackNotice,
                    ),
                  ),
                  const SizedBox(height: 10),
                  WavelogsRecordButton(
                    isRecording: _isRecording,
                    isProcessing: _isProcessing,
                    label: _isRecording ? l10n.wavelogsStopAction : l10n.wavelogsStartAction,
                    onPressed: _toggleRecording,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: Meal.validMealTypes
                        .map((type) => ChoiceChip(
                              label: Text(type.toLocalizedMealType(context), maxLines: 1, overflow: TextOverflow.ellipsis),
                              selected: _selectedMealType == type,
                              onSelected: _isProcessing ? null : (_) => setState(() => _selectedMealType = type),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _textCtrl,
                    maxLines: 3,
                    minLines: 2,
                    style: AppTypography.body(fontSize: 13, color: AppColors.textPrimary(context)),
                    decoration: InputDecoration(hintText: l10n.wavelogsTranscriptHint, contentPadding: const EdgeInsets.all(12)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          WavelogsActionBar(
            cancelLabel: l10n.wavelogsCancelAction,
            analyzeLabel: l10n.wavelogsAnalyzeAction,
            isProcessing: _isProcessing,
            onCancel: () => Navigator.of(context).pop(),
            onAnalyze: _processAudioOrText,
          ),
        ],
      ),
    );
  }
}
