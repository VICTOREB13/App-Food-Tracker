import 'dart:async';
import 'package:flutter/services.dart';

/// Port for Stage-1 on-device speech-to-text recognition.
abstract interface class ISpeechRecognitionService {
  Stream<String> get partialResults;
  Future<bool> isAvailable();
  Future<String?> listen({
    String language = 'es',
    bool preferOffline = true,
    Duration timeout = const Duration(seconds: 15),
  });
  Future<void> stop();
  Future<void> cancel();
  void dispose();
}

/// Safe `MethodChannel` bridge to Android `SpeechRecognizer` preferring offline
/// models (`EXTRA_PREFER_OFFLINE = true`). Degrades cleanly when unavailable.
class SpeechRecognitionService implements ISpeechRecognitionService {
  static const String channelName = 'com.victorengineer.foodtracker/speech_recognizer';

  final MethodChannel _channel;
  final StreamController<String> _partialController =
      StreamController<String>.broadcast();
  bool _disposed = false;

  SpeechRecognitionService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_handleIncomingCall);
  }

  Future<void> _handleIncomingCall(MethodCall call) async {
    if (_disposed || _partialController.isClosed) return;
    if (call.method == 'onPartialResult') {
      final text = call.arguments?.toString().trim() ?? '';
      if (text.isNotEmpty) {
        _partialController.add(text);
      }
    }
  }

  @override
  Stream<String> get partialResults => _partialController.stream;

  @override
  Future<bool> isAvailable() async {
    if (_disposed) return false;
    try {
      return (await _channel.invokeMethod<bool>('isAvailable')) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> listen({
    String language = 'es',
    bool preferOffline = true,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (_disposed) return null;
    try {
      final text = await _channel.invokeMethod<String>(
        'startListening',
        {
          'language': language,
          'preferOffline': preferOffline,
          'timeoutMs': timeout.inMilliseconds,
        },
      );
      final trimmed = text?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    try {
      await _channel.invokeMethod<void>('stopListening');
    } on MissingPluginException {
      // No native handler attached.
    } on PlatformException {
      // Swallow host teardown errors.
    }
  }

  @override
  Future<void> cancel() async {
    if (_disposed) return;
    try {
      await _channel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      // No native handler attached.
    } on PlatformException {
      // Swallow host teardown errors.
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _channel.setMethodCallHandler(null);
    unawaited(_cancelQuietly());
    _partialController.close();
  }

  Future<void> _cancelQuietly() async {
    try {
      await _channel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      // No native handler attached.
    } on PlatformException {
      // Best-effort teardown.
    }
  }
}
