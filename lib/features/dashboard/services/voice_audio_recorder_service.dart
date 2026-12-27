import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;

/// Hexagonal port for microphone audio capture and live waveform telemetry.
abstract interface class IVoiceAudioRecorder {
  Stream<double> get amplitudeStream;
  Stream<Duration> get elapsedStream;
  bool get isRecording;
  bool get supportsNativeCapture;
  Future<bool> start();
  Future<Uint8List?> stop();
  Future<void> cancel();
  void dispose();
}

/// Safe `MethodChannel` recorder that degrades honestly to manual dictation
/// fallback when no native host plugin handler is attached.
class PlatformChannelVoiceRecorder implements IVoiceAudioRecorder {
  static const String channelName = 'com.victorengineer.foodtracker/voice_recorder';
  static const Duration _tickInterval = Duration(milliseconds: 100);

  final MethodChannel _channel;
  final StreamController<double> _amplitudeController = StreamController<double>.broadcast();
  final StreamController<Duration> _elapsedController = StreamController<Duration>.broadcast();

  Timer? _timer;
  Duration _elapsed = Duration.zero;
  int _tickCount = 0;
  bool _isRecording = false;
  bool _supportsNativeCapture = false;
  bool _nativeSessionActive = false;
  bool _nativeStartPending = false;
  bool _pollingAmplitude = false;
  bool _disposed = false;

  PlatformChannelVoiceRecorder({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  @override Stream<double> get amplitudeStream => _amplitudeController.stream;
  @override Stream<Duration> get elapsedStream => _elapsedController.stream;
  @override bool get isRecording => _isRecording;
  @override bool get supportsNativeCapture => _supportsNativeCapture;

  @override
  Future<bool> start() async {
    if (_disposed) return false;
    if (_isRecording) return true;
    bool nativeStarted = false;
    _nativeStartPending = true;
    try {
      nativeStarted = (await _channel.invokeMethod<bool>('start')) ?? false;
    } on MissingPluginException {
      nativeStarted = false;
    } on PlatformException {
      nativeStarted = false;
    } finally {
      _nativeStartPending = false;
    }
    if (_disposed) {
      if (nativeStarted) {
        unawaited(_cancelNativeQuietly());
      }
      return false;
    }

    _supportsNativeCapture = nativeStarted;
    _nativeSessionActive = nativeStarted;
    _isRecording = true;
    _tickCount = 0;
    _elapsed = Duration.zero;
    _emitElapsed(_elapsed);
    _emitAmplitude(nativeStarted ? 0.0 : _fallbackWaveSample(0));
    _timer?.cancel();
    _timer = Timer.periodic(_tickInterval, _onTick);
    return true;
  }

  @override
  Future<Uint8List?> stop() async {
    final wasNative = _nativeSessionActive;
    _stopTimerAndResetState(resetElapsed: false);
    _emitAmplitude(0.0);
    if (!wasNative) return null;
    try {
      return await _channel.invokeMethod<Uint8List>('stop');
    } on MissingPluginException {
      _supportsNativeCapture = false;
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> cancel() async {
    final wasNative = _nativeSessionActive;
    _stopTimerAndResetState(resetElapsed: true);
    _emitAmplitude(0.0);
    _emitElapsed(Duration.zero);
    if (!wasNative) return;
    try {
      await _channel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      _supportsNativeCapture = false;
    } on PlatformException {
      // Local state is already cleared; ignore host teardown errors.
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final shouldCancelNative = _nativeSessionActive || _nativeStartPending;
    _stopTimerAndResetState(resetElapsed: true);
    if (shouldCancelNative) {
      unawaited(_cancelNativeQuietly());
    }
    _amplitudeController.close();
    _elapsedController.close();
  }

  Future<void> _cancelNativeQuietly() async {
    try {
      await _channel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      _supportsNativeCapture = false;
    } on PlatformException {
      // Teardown best-effort; ignore host errors.
    }
  }

  void _onTick(Timer timer) {
    if (_disposed || !_isRecording) {
      timer.cancel();
      return;
    }
    _tickCount += 1;
    _elapsed = Duration(milliseconds: _tickCount * _tickInterval.inMilliseconds);
    _emitElapsed(_elapsed);
    if (_nativeSessionActive) {
      _pollNativeAmplitude();
    } else {
      _emitAmplitude(_fallbackWaveSample(_tickCount));
    }
  }

  Future<void> _pollNativeAmplitude() async {
    if (_pollingAmplitude || _disposed || !_isRecording) return;
    _pollingAmplitude = true;
    try {
      final raw = await _channel.invokeMethod<num>('getAmplitude');
      if (!_disposed && _isRecording && _nativeSessionActive) {
        _emitAmplitude((raw?.toDouble() ?? 0.0).clamp(0.0, 1.0));
      }
    } on MissingPluginException {
      _nativeSessionActive = false;
      _supportsNativeCapture = false;
      if (!_disposed && _isRecording) _emitAmplitude(_fallbackWaveSample(_tickCount));
    } on PlatformException {
      if (!_disposed && _isRecording) _emitAmplitude(0.0);
    } finally {
      _pollingAmplitude = false;
    }
  }

  double _fallbackWaveSample(int tick) =>
      0.08 + (((math.sin(tick * 0.45) + 1.0) / 2.0) * 0.06);

  void _stopTimerAndResetState({required bool resetElapsed}) {
    _timer?.cancel();
    _timer = null;
    _isRecording = false;
    _nativeSessionActive = false;
    if (resetElapsed) {
      _tickCount = 0;
      _elapsed = Duration.zero;
    }
  }

  void _emitAmplitude(double value) {
    if (!_disposed && !_amplitudeController.isClosed) {
      _amplitudeController.add(value.clamp(0.0, 1.0));
    }
  }

  void _emitElapsed(Duration value) {
    if (!_disposed && !_elapsedController.isClosed) {
      _elapsedController.add(value);
    }
  }
}
