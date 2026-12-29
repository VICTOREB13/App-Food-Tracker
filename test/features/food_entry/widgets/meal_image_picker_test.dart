import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_image_picker.dart';

class _FakeXFile extends Fake implements XFile {
  final Uint8List bytes;
  final String? filePath;
  _FakeXFile(this.bytes, {this.filePath});

  @override
  String get path => filePath ?? 'missing_fake_file';

  @override
  Future<Uint8List> readAsBytes() async => bytes;
}

class _FakeImagePicker extends Fake implements ImagePicker {
  final List<XFile> cameraQueue;
  final List<XFile> multiGallery;
  final Object? pickError;
  final Object? multiError;
  final LostDataResponse? lostDataResponse;
  final bool lostDataThrows;
  double? lastMaxWidth;
  double? lastMaxHeight;
  int? lastImageQuality;
  int? lastLimit;

  _FakeImagePicker({
    this.cameraQueue = const [],
    this.multiGallery = const [],
    this.pickError,
    this.multiError,
    this.lostDataResponse,
    this.lostDataThrows = false,
  });

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    lastMaxWidth = maxWidth;
    lastMaxHeight = maxHeight;
    lastImageQuality = imageQuality;
    if (pickError != null) throw pickError!;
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
  }) async {
    lastMaxWidth = maxWidth;
    lastMaxHeight = maxHeight;
    lastImageQuality = imageQuality;
    lastLimit = limit;
    if (multiError != null) throw multiError!;
    return multiGallery;
  }

  @override
  Future<LostDataResponse> retrieveLostData() async {
    if (lostDataThrows) throw PlatformException(code: 'retrieve_failed');
    return lostDataResponse ?? LostDataResponse.empty();
  }
}

class _AsyncTrackingImageProcessor extends Fake implements ImageProcessingService {
  bool asyncCalled = false;
  bool syncCalled = false;
  final List<String?> deletedPaths = [];

  @override
  Uint8List compressAndResize(Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 74}) {
    syncCalled = true;
    return rawBytes;
  }

  @override
  Future<Uint8List> compressAndResizeAsync(Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 74}) async {
    asyncCalled = true;
    return rawBytes;
  }

  @override
  Future<NativeImageTransformOutput?> compressAndResizeFileAsync(
    String inputPath, {
    int targetMaxDimension = ImageProcessingService.maxDimension,
    int quality = ImageProcessingService.jpegQuality,
    int? thumbnailMaxDimension,
    int thumbnailQuality = ImageProcessingService.jpegQuality,
    String? outputPath,
    String? thumbnailOutputPath,
    bool computeQualityMetrics = false,
  }) async =>
      null;

  @override
  Future<String> saveMealImage(Uint8List imageBytes, {String? mealType, DateTime? date, String? mealId, int? index, Directory? customDirectory}) async =>
      '/tmp/saved_meal.jpg';

  @override
  Future<void> deleteMealImage(String? filePath) async {
    deletedPaths.add(filePath);
  }
}

void main() {
  group('meal_image_picker Widget Tests', () {
    late _AsyncTrackingImageProcessor processor;

    setUp(() {
      processor = _AsyncTrackingImageProcessor();
      ImageProcessingService.setMockInstance(processor);
    });

    tearDown(() {
      ImageProcessingService.resetInstance();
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
      expect(saved, equals('/tmp/saved_meal.jpg'));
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
      expect(picker.lastMaxWidth, equals(1280));
      expect(picker.lastMaxHeight, equals(1280));
      expect(picker.lastImageQuality, equals(85));
      expect(picker.lastLimit, equals(3));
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
      expect(picker.lastMaxWidth, equals(1280));
      expect(picker.lastMaxHeight, equals(1280));
      expect(picker.lastImageQuality, equals(85));
    });

    testWidgets('pickAndSaveMealImage keeps currentPath and deletes temp picker file', (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('picker_temp_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final tempFile = File('${tempDir.path}${Platform.pathSeparator}captured.jpg');
      tempFile.writeAsBytesSync([1, 2, 3]);
      final picker = _FakeImagePicker(
        cameraQueue: [_FakeXFile(Uint8List.fromList([1, 2, 3]), filePath: tempFile.path)],
      );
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
                    currentPath: '/tmp/existing_meal_image.jpg',
                    picker: picker,
                  );
                },
                child: const Text('Pick Replace'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Replace'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cámara'));
      await tester.pumpAndSettle();

      expect(saved, equals('/tmp/saved_meal.jpg'));
      expect(processor.deletedPaths, isEmpty);
      expect(tempFile.existsSync(), isFalse);
      expect(picker.lastMaxWidth, equals(1280));
      expect(picker.lastMaxHeight, equals(1280));
      expect(picker.lastImageQuality, equals(85));
    });

    testWidgets('pickAndSaveMealImage returns null when picker throws PlatformException', (tester) async {
      final picker = _FakeImagePicker(
        pickError: PlatformException(code: 'camera_access_denied'),
      );
      String? saved = 'unchanged';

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
                child: const Text('Pick Denied'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Denied'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cámara'));
      await tester.pumpAndSettle();

      expect(saved, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pickMultiAngleMealImages returns null when picker throws', (tester) async {
      final picker = _FakeImagePicker(
        multiError: PlatformException(code: 'already_active'),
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
                child: const Text('Pick Multi Error'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Multi Error'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Galería (2-3 fotos)'));
      await tester.pumpAndSettle();

      expect(frames, isNull);
      expect(tester.takeException(), isNull);
    });
  });

  group('meal_image_picker lost camera data', () {
    test('recoverLostCameraImageBytes returns bytes and deletes temp file', () async {
      final tempDir = await Directory.systemTemp.createTemp('picker_lost_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final tempFile = File('${tempDir.path}${Platform.pathSeparator}lost.jpg');
      await tempFile.writeAsBytes([7, 8, 9]);
      final picker = _FakeImagePicker(
        lostDataResponse: LostDataResponse(
          file: _FakeXFile(Uint8List.fromList([7, 8, 9]), filePath: tempFile.path),
        ),
      );

      final recovered = await recoverLostCameraImageBytes(picker: picker);

      expect(recovered, equals(Uint8List.fromList([7, 8, 9])));
      expect(await tempFile.exists(), isFalse);
    });

    test('recoverLostCameraImageBytes handles empty and throwing responses safely', () async {
      expect(await recoverLostCameraImageBytes(picker: _FakeImagePicker()), isNull);
      expect(
        await recoverLostCameraImageBytes(picker: _FakeImagePicker(lostDataThrows: true)),
        isNull,
      );
    });
  });
}
