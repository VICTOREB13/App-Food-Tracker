import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/platform/background_analysis_service.dart';

class _FakeBackgroundAnalysisService extends Fake
    implements BackgroundAnalysisService {
  final List<String> calls = [];

  @override
  Future<bool> start({required String title, required String text}) async {
    calls.add('start:$title:$text');
    return true;
  }

  @override
  Future<bool> update({required String title, required String text}) async {
    calls.add('update:$title:$text');
    return true;
  }

  @override
  Future<bool> stop() async {
    calls.add('stop');
    return true;
  }

  @override
  Future<bool> isMeteredNetwork() async => true;

  @override
  Future<bool> isOnline() async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(BackgroundAnalysisService.channelName);

  group('BackgroundAnalysisService', () {
    late List<MethodCall> recordedCalls;

    setUp(() {
      recordedCalls = [];
      BackgroundAnalysisService.resetInstance();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    tearDown(() {
      BackgroundAnalysisService.resetInstance();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('exposes canonical channel name constant', () {
      expect(
        BackgroundAnalysisService.channelName,
        equals('com.victorengineer.foodtracker/background_analysis'),
      );
    });

    test('acts as a safe no-op on non-Android platforms', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return true;
      });

      final service = BackgroundAnalysisService.forTesting(
        channel: channel,
        isAndroidOverride: () => false,
      );

      expect(await service.start(title: 'Food', text: 'Working'), isFalse);
      expect(await service.update(title: 'Food', text: 'Saving'), isFalse);
      expect(await service.stop(), isFalse);
      expect(await service.isMeteredNetwork(), isFalse);
      expect(await service.isOnline(), isTrue);
      expect(recordedCalls, isEmpty);
    });

    test('invokes start, update, and stop with expected payloads on Android',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return true;
      });

      final service = BackgroundAnalysisService.forTesting(
        channel: channel,
        isAndroidOverride: () => true,
      );

      expect(
        await service.start(title: 'Food Tracker', text: 'Queued'),
        isTrue,
      );
      expect(
        await service.update(title: 'Food Tracker', text: 'Analyzing'),
        isTrue,
      );
      expect(await service.stop(), isTrue);

      expect(recordedCalls.map((c) => c.method).toList(), [
        'start',
        'update',
        'stop',
      ]);
      expect(recordedCalls[0].arguments, {
        'title': 'Food Tracker',
        'text': 'Queued',
      });
      expect(recordedCalls[1].arguments, {
        'title': 'Food Tracker',
        'text': 'Analyzing',
      });
      expect(recordedCalls[2].arguments, isNull);
    });

    test('returns network metering and connectivity states with null defaults',
        () async {
      bool? nextMetered = true;
      bool? nextOnline = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        switch (call.method) {
          case 'isMeteredNetwork':
            return nextMetered;
          case 'isOnline':
            return nextOnline;
          default:
            return null;
        }
      });

      final service = BackgroundAnalysisService.forTesting(
        channel: channel,
        isAndroidOverride: () => true,
      );

      expect(await service.isMeteredNetwork(), isTrue);
      expect(await service.isOnline(), isFalse);

      nextMetered = false;
      nextOnline = true;
      expect(await service.isMeteredNetwork(), isFalse);
      expect(await service.isOnline(), isTrue);

      nextMetered = null;
      nextOnline = null;
      expect(await service.isMeteredNetwork(), isFalse);
      expect(await service.isOnline(), isTrue);
    });

    test('handles PlatformException gracefully without throwing', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'FGS_ERROR', message: 'Not allowed');
      });

      final service = BackgroundAnalysisService.forTesting(
        channel: channel,
        isAndroidOverride: () => true,
      );

      expect(await service.start(title: 'Food', text: 'Queued'), isFalse);
      expect(await service.update(title: 'Food', text: 'Saving'), isFalse);
      expect(await service.stop(), isFalse);
      expect(await service.isMeteredNetwork(), isFalse);
      expect(await service.isOnline(), isTrue);
    });

    test('handles MissingPluginException gracefully without throwing',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw MissingPluginException('No implementation found');
      });

      final service = BackgroundAnalysisService.forTesting(
        channel: channel,
        isAndroidOverride: () => true,
      );

      expect(await service.start(title: 'Food', text: 'Queued'), isFalse);
      expect(await service.update(title: 'Food', text: 'Saving'), isFalse);
      expect(await service.stop(), isFalse);
      expect(await service.isMeteredNetwork(), isFalse);
      expect(await service.isOnline(), isTrue);
    });

    test('supports singleton mock injection and reset for tests', () async {
      final fake = _FakeBackgroundAnalysisService();
      BackgroundAnalysisService.setMockInstance(fake);

      expect(
        await BackgroundAnalysisService.instance.start(
          title: 'Food Tracker',
          text: 'Queued',
        ),
        isTrue,
      );
      expect(
        await BackgroundAnalysisService.instance.update(
          title: 'Food Tracker',
          text: 'Saving',
        ),
        isTrue,
      );
      expect(await BackgroundAnalysisService.instance.stop(), isTrue);
      expect(await BackgroundAnalysisService.instance.isMeteredNetwork(), isTrue);
      expect(await BackgroundAnalysisService.instance.isOnline(), isFalse);
      expect(fake.calls, [
        'start:Food Tracker:Queued',
        'update:Food Tracker:Saving',
        'stop',
      ]);

      BackgroundAnalysisService.resetInstance();
      expect(identical(BackgroundAnalysisService.instance, fake), isFalse);
    });
  });
}
