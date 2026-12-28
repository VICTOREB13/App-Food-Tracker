import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Structured OCR output returned by the bundled Android ML Kit recognizer.
@immutable
class MlKitOcrResult {
  final String text;
  final List<String> blocks;

  const MlKitOcrResult({
    required this.text,
    this.blocks = const [],
  });

  bool get isEmpty => text.trim().isEmpty;

  factory MlKitOcrResult.fromMap(Map<Object?, Object?> map) {
    final rawBlocks = map['blocks'];
    final blocks = rawBlocks is List
        ? rawBlocks
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];
    return MlKitOcrResult(
      text: map['text']?.toString() ?? '',
      blocks: blocks,
    );
  }
}

/// Safe `MethodChannel` bridge to bundled offline Google ML Kit on Android.
/// Degrades gracefully (`false` / `null`) on desktop, tests, or host errors.
class MlKitService {
  static const String channelName = 'com.victorengineer.foodtracker/mlkit';

  static MlKitService? _mockInstance;
  static final MlKitService _defaultInstance = MlKitService();

  static MlKitService get instance => _mockInstance ?? _defaultInstance;

  @visibleForTesting
  static void setMockInstance(MlKitService? mock) => _mockInstance = mock;

  @visibleForTesting
  static void resetInstance() => _mockInstance = null;

  final MethodChannel _channel;

  MlKitService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  Future<bool> isAvailable() async {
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

  Future<MlKitOcrResult?> ocrFromPath(String path) async {
    if (path.trim().isEmpty) return null;
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'ocrFromPath',
        {'path': path.trim()},
      );
      if (raw == null) return null;
      final parsed = MlKitOcrResult.fromMap(raw);
      return parsed.isEmpty ? null : parsed;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<MlKitOcrResult?> ocrFromBytes(Uint8List bytes) async {
    if (bytes.isEmpty) return null;
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'ocrFromBytes',
        {'bytes': bytes},
      );
      if (raw == null) return null;
      final parsed = MlKitOcrResult.fromMap(raw);
      return parsed.isEmpty ? null : parsed;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> scanBarcodeFromPath(String path) async {
    if (path.trim().isEmpty) return null;
    try {
      final code = await _channel.invokeMethod<String>(
        'scanBarcodeFromPath',
        {'path': path.trim()},
      );
      final trimmed = code?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> scanBarcodeFromCamera() async {
    try {
      final code = await _channel.invokeMethod<String>('scanBarcodeFromCamera');
      final trimmed = code?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
