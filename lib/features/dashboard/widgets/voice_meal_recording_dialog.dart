import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/features/dashboard/services/speech_recognition_service.dart';
import 'package:food_tracker/features/dashboard/services/voice_audio_recorder_service.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/wavelogs_bottom_sheet.dart';

export 'package:food_tracker/features/dashboard/widgets/voice/wavelogs_bottom_sheet.dart'
    show VoiceVisionFactory;

/// Opens the Wavelogs modal bottom sheet while preserving the legacy caller API.
Future<void> showVoiceMealRecordingDialog(
  BuildContext context, {
  IVisionModelProvider? visionService,
  VoiceVisionFactory? visionFactory,
  IVoiceAudioRecorder? recorder,
  ISpeechRecognitionService? speechService,
}) {
  return showWavelogsBottomSheet(
    context,
    visionService: visionService,
    visionFactory: visionFactory,
    recorder: recorder,
    speechService: speechService,
  );
}

/// Backward-compatible widget wrapper delegating to [WavelogsBottomSheet].
class VoiceMealRecordingDialog extends StatelessWidget {
  final IVisionModelProvider? visionService;
  final VoiceVisionFactory? visionFactory;
  final IVoiceAudioRecorder? recorder;
  final ISpeechRecognitionService? speechService;

  const VoiceMealRecordingDialog({
    super.key,
    this.visionService,
    this.visionFactory,
    this.recorder,
    this.speechService,
  });

  @override
  Widget build(BuildContext context) {
    return WavelogsBottomSheet(
      visionService: visionService,
      visionFactory: visionFactory,
      recorder: recorder,
      speechService: speechService,
    );
  }
}
