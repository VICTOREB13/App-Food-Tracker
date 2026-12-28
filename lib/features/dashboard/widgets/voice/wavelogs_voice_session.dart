import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/features/dashboard/services/speech_recognition_service.dart';
import 'package:food_tracker/features/dashboard/services/voice_audio_recorder_service.dart';

/// Coordinates 2-stage voice capture: prefers on-device Android
/// [ISpeechRecognitionService] (offline-first, zero audio upload) and falls back
/// seamlessly to `.m4a` capture via [IVoiceAudioRecorder] when STT is unavailable.
class WavelogsVoiceSession {
  final IVoiceAudioRecorder recorder;
  final ISpeechRecognitionService speechService;
  final bool preferSpeechToText;

  StreamSubscription<String>? _partialSub;
  bool _isListeningStt = false;
  bool _disposed = false;

  WavelogsVoiceSession({
    required this.recorder,
    required this.speechService,
    required this.preferSpeechToText,
  });

  bool get isActive => _isListeningStt || recorder.isRecording;
  bool get isListeningStt => _isListeningStt;

  void attachTranscriptListener(void Function(String text) onTranscript) {
    _partialSub?.cancel();
    _partialSub = speechService.partialResults.listen((text) {
      if (!_disposed) onTranscript(text);
    });
  }

  /// Starts STT first when enabled and available; otherwise falls back to `.m4a` recorder.
  Future<bool> start({
    required String language,
    required void Function(String text) onFinalTranscript,
    required VoidCallback onStateChanged,
  }) async {
    if (_disposed) return false;
    if (preferSpeechToText) {
      final sttAvailable = await speechService.isAvailable();
      if (_disposed) return false;
      if (sttAvailable) {
        _isListeningStt = true;
        onStateChanged();
        unawaited(
          speechService.listen(language: language).then((transcript) async {
            if (_disposed) return;
            _isListeningStt = false;
            if (transcript != null && transcript.trim().isNotEmpty) {
              onFinalTranscript(transcript.trim());
            }
            onStateChanged();
          }),
        );
        return true;
      }
    }
    return await recorder.start();
  }

  Future<Uint8List?> stop() async {
    if (_isListeningStt) {
      _isListeningStt = false;
      await speechService.stop();
      return null;
    }
    if (recorder.isRecording) {
      return await recorder.stop();
    }
    return null;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _partialSub?.cancel();
    _partialSub = null;
    speechService.dispose();
    recorder.dispose();
  }
}
