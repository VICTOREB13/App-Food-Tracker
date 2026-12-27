import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/storage_mode.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('food_tracker_storage_fix_test_');
    MealImageStorageResolver.resetTestOverrides();
    ImageProcessingService.resetInstance();
    MealImageStorageResolver.debugIsAndroid = true;
    MealImageStorageResolver.debugDocsDir = () async => Directory(tempDir.path);
  });

  tearDown(() async {
    MealImageStorageResolver.resetTestOverrides();
    ImageProcessingService.resetInstance();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  group('MealImageStorageResolver storage mode ordering', () {
    test('public mode puts Android public pictures path before app documents dir', () async {
      final dirs = await MealImageStorageResolver.getCandidateDirectories(
        storageMode: StorageMode.public,
      );
      final paths = dirs.map((d) => d.path).toList();
      final publicIndex = paths.indexOf(MealImageStorageResolver.androidPublicPicturesPath);
      final docsIndex = paths.indexOf(p.join(tempDir.path, 'Pictures', 'FoodTracker', 'images'));

      expect(publicIndex, isNonNegative);
      expect(docsIndex, isNonNegative);
      expect(publicIndex, lessThan(docsIndex));
    });

    test('private mode puts app documents dir first and excludes public pictures path', () async {
      final dirs = await MealImageStorageResolver.getCandidateDirectories(
        storageMode: StorageMode.private,
      );
      final paths = dirs.map((d) => d.path).toList();

      expect(paths.first, equals(p.join(tempDir.path, 'Pictures', 'FoodTracker', 'images')));
      expect(paths, isNot(contains(MealImageStorageResolver.androidPublicPicturesPath)));
    });

    test('customDirectory stays highest priority in both storage modes', () async {
      final custom = Directory(p.join(tempDir.path, 'custom_dir'));
      final publicDirs = await MealImageStorageResolver.getCandidateDirectories(
        customDirectory: custom,
        storageMode: StorageMode.public,
      );
      final privateDirs = await MealImageStorageResolver.getCandidateDirectories(
        customDirectory: custom,
        storageMode: StorageMode.private,
      );

      expect(publicDirs.first.path, equals(custom.path));
      expect(privateDirs.first.path, equals(custom.path));
    });
  });

  group('MealImageStorageResolver MediaStore integration', () {
    test('public Android save uses MediaStore hook path directly', () async {
      final calls = <Map<String, Object?>>[];
      const mediaStorePath =
          '/storage/emulated/0/Pictures/FoodTracker/images/2026_06_30_B_01.jpg';
      MealImageStorageResolver.debugSaveToGallery =
          (bytes, relativePath, displayName, mimeType) async {
        calls.add({
          'bytes': bytes,
          'relativePath': relativePath,
          'displayName': displayName,
          'mimeType': mimeType,
        });
        return mediaStorePath;
      };
      final imageBytes = Uint8List.fromList([1, 2, 3, 4]);

      final savedPath = await MealImageStorageResolver.writeImageWithAntiCollision(
        imageBytes: imageBytes,
        date: DateTime(2026, 6, 30, 8, 30),
        typeCode: 'B',
        storageMode: StorageMode.public,
      );

      expect(savedPath, equals(mediaStorePath));
      expect(calls.length, equals(1));
      expect(calls.single['bytes'], equals(imageBytes));
      expect(calls.single['relativePath'], equals('Pictures/FoodTracker/images'));
      expect(calls.single['displayName'], equals('2026_06_30_B_01.jpg'));
      expect(calls.single['mimeType'], equals('image/jpeg'));
    });

    test('delete routes Android public paths through MediaStore hook', () async {
      final deletedPaths = <String>[];
      MealImageStorageResolver.debugDeletePublicImage = (path) async {
        deletedPaths.add(path);
        return true;
      };
      const publicPath =
          '/storage/emulated/0/Pictures/FoodTracker/images/2026_06_30_B_01.jpg';

      final deleted = await MealImageStorageResolver.deleteImageViaMediaStore(publicPath);

      expect(deleted, isTrue);
      expect(deletedPaths, equals([publicPath]));
    });

    test('delete falls back to File.delete for private paths', () async {
      final file = File(p.join(tempDir.path, 'private_meal.jpg'));
      await file.writeAsBytes([9, 8, 7]);

      final deleted = await MealImageStorageResolver.deleteImageViaMediaStore(file.path);

      expect(deleted, isTrue);
      expect(await file.exists(), isFalse);
    });
  });

  group('ImageProcessingService storage and compression fixes', () {
    test('saveMealImage infers by time with null mealType and non-null mealId', () async {
      final customDir = Directory(p.join(tempDir.path, 'meal_save'));
      final savedPath = await ImageProcessingService.instance.saveMealImage(
        Uint8List.fromList([1, 2, 3]),
        mealType: null,
        date: DateTime(2026, 6, 30, 8, 30),
        mealId: '550e8400-e29b-41d4-a716-446655440000',
        customDirectory: customDir,
      );

      expect(p.basename(savedPath), equals('2026_06_30_B_01.jpg'));
      expect(p.basename(savedPath), isNot(contains('_O_')));
      expect(await File(savedPath).exists(), isTrue);
    });

    test('default JPEG quality is 74 and produces smaller bytes than quality 85', () {
      expect(ImageProcessingService.jpegQuality, equals(74));
      final image = img.Image(width: 1000, height: 800);
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          image.setPixelRgb(
            x,
            y,
            (x * 37 + y * 17) % 256,
            (x * 13 + y * 53) % 256,
            (x * 29 + y * 7) % 256,
          );
        }
      }
      final source = Uint8List.fromList(img.encodeJpg(image, quality: 95));

      final defaultBytes = ImageProcessingService.instance.compressAndResize(source);
      final quality85Bytes = ImageProcessingService.instance.compressAndResize(
        source,
        quality: 85,
      );

      expect(img.decodeImage(defaultBytes), isNotNull);
      expect(img.decodeImage(quality85Bytes), isNotNull);
      expect(defaultBytes.length, lessThan(quality85Bytes.length));
    });

    test('compressAndResize short-circuits compact upright JPEG and bakes EXIF orientation', () {
      final service = ImageProcessingService.instance;
      final small = img.Image(width: 640, height: 480);
      img.fill(small, color: img.ColorRgb8(20, 40, 60));
      small.exif.imageIfd.orientation = 1;
      final compact = Uint8List.fromList(img.encodeJpg(small, quality: 74));
      final passthrough = service.compressAndResize(compact);
      expect(identical(passthrough, compact), isTrue);

      final rotated = img.Image(width: 800, height: 600);
      rotated.exif.imageIfd.orientation = 6;
      final rotatedJpg = Uint8List.fromList(img.encodeJpg(rotated, quality: 74));
      final baked = img.decodeImage(service.compressAndResize(rotatedJpg));
      expect(baked, isNotNull);
      expect(baked!.width, equals(576));
      expect(baked.height, equals(768));
    });
  });
}
