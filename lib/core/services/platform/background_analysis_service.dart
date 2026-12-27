import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform wrapper for Android foreground meal-analysis survival and
/// active network metering/connectivity inspection.
///
/// Acts as a safe no-op on non-Android platforms and swallows platform errors
/// so background analysis never fails due to OS or channel restrictions.
class BackgroundAnalysisService {
  static const String channelName =
      'com.victorengineer.foodtracker/background_analysis';

  static BackgroundAnalysisService? _mockInstance;
  static final BackgroundAnalysisService _defaultInstance =
      BackgroundAnalysisService._();

  static BackgroundAnalysisService get instance =>
      _mockInstance ?? _defaultInstance;

  @visibleForTesting
  static void setMockInstance(BackgroundAnalysisService? mock) {
    _mockInstance = mock;
  }

  @visibleForTesting
  static void resetInstance() {
    _mockInstance = null;
  }

  final MethodChannel _channel;
  final bool Function()? _isAndroidOverride;

  BackgroundAnalysisService._({
    MethodChannel? channel,
    bool Function()? isAndroidOverride,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _isAndroidOverride = isAndroidOverride;

  @visibleForTesting
  factory BackgroundAnalysisService.forTesting({
    MethodChannel? channel,
    bool Function()? isAndroidOverride,
  }) =>
      BackgroundAnalysisService._(
        channel: channel,
        isAndroidOverride: isAndroidOverride,
      );

  bool get _isAndroid =>
      _isAndroidOverride?.call() ?? (!kIsWeb && Platform.isAndroid);

  Future<bool> start({required String title, required String text}) async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('start', {
        'title': title,
        'text': text,
      });
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('[BackgroundAnalysisService] start failed: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('[BackgroundAnalysisService] start unexpected error: $e');
      return false;
    }
  }

  Future<bool> update({required String title, required String text}) async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('update', {
        'title': title,
        'text': text,
      });
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('[BackgroundAnalysisService] update failed: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('[BackgroundAnalysisService] update unexpected error: $e');
      return false;
    }
  }

  Future<bool> stop() async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('stop');
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('[BackgroundAnalysisService] stop failed: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('[BackgroundAnalysisService] stop unexpected error: $e');
      return false;
    }
  }

  Future<bool> isMeteredNetwork() async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('isMeteredNetwork');
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint(
        '[BackgroundAnalysisService] isMeteredNetwork failed: ${e.message}',
      );
      return false;
    } catch (e) {
      debugPrint(
        '[BackgroundAnalysisService] isMeteredNetwork unexpected error: $e',
      );
      return false;
    }
  }

  Future<bool> isOnline() async {
    if (!_isAndroid) return true;
    try {
      final result = await _channel.invokeMethod<bool>('isOnline');
      return result ?? true;
    } on PlatformException catch (e) {
      debugPrint('[BackgroundAnalysisService] isOnline failed: ${e.message}');
      return true;
    } catch (e) {
      debugPrint('[BackgroundAnalysisService] isOnline unexpected error: $e');
      return true;
    }
  }
}
