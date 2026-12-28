import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/dashboard/services/speech_recognition_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.victorengineer.foodtracker/speech_test');
  late SpeechRecognitionService service;
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    service = SpeechRecognitionService(channel: channel);
  });

  tearDown(() {
    service.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('SpeechRecognitionService', () {
    test('happy path: passes offline-first options and returns final transcript', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'isAvailable') return true;
        if (call.method == 'startListening') return '200g de pollo';
        return true;
      });

      expect(await service.isAvailable(), isTrue);
      final text = await service.listen(
        language: 'es',
        preferOffline: true,
        timeout: const Duration(seconds: 12),
      );
      expect(text, equals('200g de pollo'));
      final args = calls.last.arguments as Map;
      expect(args['language'], equals('es'));
      expect(args['preferOffline'], isTrue);
      expect(args['timeoutMs'], equals(12000));
    });

    test('happy path: streams incoming partial results from native host', () async {
      final partials = <String>[];
      final sub = service.partialResults.listen(partials.add);

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        channel.name,
        const StandardMethodCodec()
            .encodeMethodCall(const MethodCall('onPartialResult', 'dos hue')),
        (_) {},
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        channel.name,
        const StandardMethodCodec()
            .encodeMethodCall(const MethodCall('onPartialResult', 'dos huevos')),
        (_) {},
      );

      await pumpEventQueue();
      expect(partials, equals(['dos hue', 'dos huevos']));
      await sub.cancel();
    });

    test('edge: PlatformException and MissingPluginException degrade safely', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'UNAVAILABLE', message: 'offline pack missing');
      });

      expect(await service.isAvailable(), isFalse);
      expect(await service.listen(), isNull);
      await service.stop();
      await service.cancel();
    });

    test('boundary: whitespace transcript normalizes to null', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => '   ');

      expect(await service.listen(), isNull);
    });
  });
}
