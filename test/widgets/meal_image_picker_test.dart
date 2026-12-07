import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_image_picker.dart';

class _FakeXFile extends Fake implements XFile {
  final Uint8List bytes;
  _FakeXFile(this.bytes);

  @override
  Future<Uint8List> readAsBytes() async => bytes;
}

class _FakeImagePicker extends Fake implements ImagePicker {
  final List<XFile> cameraQueue;
  final List<XFile> multiGallery;

  _FakeImagePicker({this.cameraQueue = const [], this.multiGallery = const []});

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    if (cameraQueue.isEmpty) return null;
    return cameraQueue.removeAt(0);
  }

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async =>
      multiGallery;
}

class _AsyncTrackingImageProcessor extends Fake implements ImageProcessingService {
  final Directory dir;
  bool asyncCalled = false;
  bool syncCalled = false;

  _AsyncTrackingImageProcessor(this.dir);

  @override
  Uint8List compressAndResize(Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 85}) {
    syncCalled = true;
    return rawBytes;
  }

  @override
  Future<Uint8List> compressAndResizeAsync(Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 85}) async {
    asyncCalled = true;
    return rawBytes;
  }

  @override
  Future<String> saveMealImage(Uint8List imageBytes, {String? mealType, DateTime? date, String? mealId, int? index, Directory? customDirectory}) async {
    final file = File('${dir.path}/saved.jpg');
    await file.writeAsBytes(imageBytes);
    return file.path;
  }

  @override
  Future<void> deleteMealImage(String? filePath) async {}
}

void main() {
  group('meal_image_picker Widget Tests', () {
    late Directory tempDir;
    late _AsyncTrackingImageProcessor processor;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('picker_test_');
      processor = _AsyncTrackingImageProcessor(tempDir);
      ImageProcessingService.setMockInstance(processor);
    });

    tearDown(() async {
      ImageProcessingService.resetInstance();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    testWidgets('pickAndSaveMealImage uses compressAndResizeAsync instead of sync resize', (tester) async {
      final picker = _FakeImagePicker(cameraQueue: [_FakeXFile(Uint8List.fromList([1, 2, 3]))]);
      String? saved;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  saved = await pickAndSaveMealImage(
                    context: context,
                    mealType: 'Almuerzo',
                    date: DateTime(2026, 10, 4),
                    picker: picker,
                  );
                },
                child: const Text('Pick Single'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Single'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cámara'));
      await tester.pumpAndSettle();

      expect(processor.asyncCalled, isTrue);
      expect(processor.syncCalled, isFalse);
      expect(saved, isNotNull);
    });

    testWidgets('pickMultiAngleMealImages caps gallery selection at 3 frames', (tester) async {
      final picker = _FakeImagePicker(
        multiGallery: [
          _FakeXFile(Uint8List.fromList([1])),
          _FakeXFile(Uint8List.fromList([2])),
          _FakeXFile(Uint8List.fromList([3])),
          _FakeXFile(Uint8List.fromList([4])),
        ],
      );
      List<Uint8List>? frames;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  frames = await pickMultiAngleMealImages(context: context, picker: picker);
                },
                child: const Text('Pick Multi'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Multi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Galería (2-3 fotos)'));
      await tester.pumpAndSettle();

      expect(frames?.length, equals(3));
    });

    testWidgets('pickMultiAngleMealImages supports sequential camera angles', (tester) async {
      final picker = _FakeImagePicker(
        cameraQueue: [
          _FakeXFile(Uint8List.fromList([11])),
          _FakeXFile(Uint8List.fromList([22])),
        ],
      );
      List<Uint8List>? frames;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  frames = await pickMultiAngleMealImages(context: context, picker: picker);
                },
                child: const Text('Pick Camera Multi'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Camera Multi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cámara (2-3 ángulos)'));
      await tester.pumpAndSettle();

      expect(find.text('Ángulo 1/3 listo'), findsOneWidget);
      await tester.tap(find.text('Otro ángulo'));
      await tester.pumpAndSettle();

      expect(find.text('Ángulo 2/3 listo'), findsOneWidget);
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();

      expect(frames?.length, equals(2));
    });
  });
}
