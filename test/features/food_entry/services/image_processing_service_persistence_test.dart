import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory tempTestDir;
  late Database db;

  setUp(() async {
    tempTestDir = await Directory.systemTemp.createTemp('food_tracker_img_test_');

    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async {
          await db.rawQuery('PRAGMA journal_mode = WAL;');
          await db.execute('PRAGMA synchronous = NORMAL;');
          await db.execute('PRAGMA foreign_keys = ON;');
        },
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE meals (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              meal_type TEXT NOT NULL,
              date TEXT NOT NULL,
              image_path TEXT,
              calories REAL NOT NULL,
              protein REAL NOT NULL,
              carbs REAL NOT NULL,
              fat REAL NOT NULL,
              notes TEXT,
              ai_breakdown_json TEXT
            )
          ''');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_date ON meals(date);');
        },
      ),
    );
    DatabaseService.instance.setDatabaseForTesting(db);
  });

  tearDown(() async {
    await db.close();
    await DatabaseService.instance.closeForTesting();
    if (await tempTestDir.exists()) {
      await tempTestDir.delete(recursive: true);
    }
  });

  group('ImageProcessingService Tests', () {
    test('saveMealImage saves image with exact YYYY_MM_DD_{TYPE}_{INDEX}.jpg nomenclature', () async {
      final service = ImageProcessingService.instance;
      final testBytes = Uint8List.fromList([10, 20, 30, 40]);
      final targetSubdir = Directory(p.join(tempTestDir.path, 'custom_storage', 'images'));
      final targetDate = DateTime(2026, 6, 30, 9, 0);

      // Save first Breakfast image for 2026-06-30
      final savedPath = await service.saveMealImage(
        testBytes,
        mealType: 'Breakfast',
        date: targetDate,
        customDirectory: targetSubdir,
      );

      expect(savedPath, isNotEmpty);
      expect(p.basename(savedPath), equals('2026_06_30_B_01.jpg'));

      final savedFile = File(savedPath);
      expect(await savedFile.exists(), isTrue);
      expect(await savedFile.readAsBytes(), equals(testBytes));
    });

    test('saveMealImage automatically infers mealType by time when mealType is omitted', () async {
      final service = ImageProcessingService.instance;
      final testBytes = Uint8List.fromList([42, 43]);
      final targetSubdir = Directory(p.join(tempTestDir.path, 'inferred_storage', 'images'));

      // 08:30 AM -> Desayuno (B)
      final morningDate = DateTime(2026, 6, 30, 8, 30);
      final morningPath = await service.saveMealImage(
        testBytes,
        date: morningDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(morningPath), equals('2026_06_30_B_01.jpg'));

      // 13:30 PM -> Almuerzo (L)
      final lunchDate = DateTime(2026, 6, 30, 13, 30);
      final lunchPath = await service.saveMealImage(
        testBytes,
        date: lunchDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(lunchPath), equals('2026_06_30_L_01.jpg'));
    });

    test('saveMealImage increments index sequentially for same date and meal type', () async {
      final service = ImageProcessingService.instance;
      final testBytes = Uint8List.fromList([1, 2, 3]);
      final targetSubdir = Directory(p.join(tempTestDir.path, 'sequential_storage', 'images'));
      final targetDate = DateTime(2026, 6, 30);

      // First breakfast: 2026_06_30_B_01.jpg
      final path1 = await service.saveMealImage(
        testBytes,
        mealType: 'Desayuno',
        date: targetDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(path1), equals('2026_06_30_B_01.jpg'));

      // Second breakfast on same day: 2026_06_30_B_02.jpg
      final path2 = await service.saveMealImage(
        testBytes,
        mealType: 'Desayuno',
        date: targetDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(path2), equals('2026_06_30_B_02.jpg'));

      // Third breakfast on same day: 2026_06_30_B_03.jpg
      final path3 = await service.saveMealImage(
        testBytes,
        mealType: 'Desayuno',
        date: targetDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(path3), equals('2026_06_30_B_03.jpg'));
    });

    test('saveMealImage tracks independent indices for different meal types on same date', () async {
      final service = ImageProcessingService.instance;
      final testBytes = Uint8List.fromList([5, 6, 7]);
      final targetSubdir = Directory(p.join(tempTestDir.path, 'multi_meal_storage', 'images'));
      final targetDate = DateTime(2026, 6, 30);

      // Breakfast 01
      final b1 = await service.saveMealImage(
        testBytes,
        mealType: 'Breakfast',
        date: targetDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(b1), equals('2026_06_30_B_01.jpg'));

      // Lunch 01
      final l1 = await service.saveMealImage(
        testBytes,
        mealType: 'Lunch',
        date: targetDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(l1), equals('2026_06_30_L_01.jpg'));

      // Dinner 01
      final d1 = await service.saveMealImage(
        testBytes,
        mealType: 'Dinner',
        date: targetDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(d1), equals('2026_06_30_D_01.jpg'));

      // Snack 01
      final s1 = await service.saveMealImage(
        testBytes,
        mealType: 'Snack',
        date: targetDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(s1), equals('2026_06_30_S_01.jpg'));

      // Second Lunch on same day: 2026_06_30_L_02.jpg
      final l2 = await service.saveMealImage(
        testBytes,
        mealType: 'Almuerzo',
        date: targetDate,
        customDirectory: targetSubdir,
      );
      expect(p.basename(l2), equals('2026_06_30_L_02.jpg'));
    });

    test('saveMealImage respects explicitIndex and avoids collisions safely', () async {
      final service = ImageProcessingService.instance;
      final testBytes = Uint8List.fromList([8, 9, 10]);
      final targetSubdir = Directory(p.join(tempTestDir.path, 'explicit_index_storage', 'images'));
      final targetDate = DateTime(2026, 6, 30);

      final explicitPath = await service.saveMealImage(
        testBytes,
        mealType: 'Cena',
        date: targetDate,
        index: 5,
        customDirectory: targetSubdir,
      );
      expect(p.basename(explicitPath), equals('2026_06_30_D_05.jpg'));

      // If explicit index 5 already exists, collision guard advances to 06
      final collisionPath = await service.saveMealImage(
        testBytes,
        mealType: 'Cena',
        date: targetDate,
        index: 5,
        customDirectory: targetSubdir,
      );
      expect(p.basename(collisionPath), equals('2026_06_30_D_06.jpg'));
    });

    test('saveMealImage falls back gracefully when primary candidate fails', () async {
      final service = ImageProcessingService.instance;
      final testBytes = Uint8List.fromList([100, 101, 102]);

      // Execution without customDirectory on test platform will fall back safely to temp directory
      final savedPath = await service.saveMealImage(
        testBytes,
        mealType: 'Almuerzo',
        date: DateTime(2026, 6, 30),
      );
      expect(savedPath, isNotEmpty);
      expect(savedPath, contains('FoodTracker'));
      expect(savedPath, contains('images'));
      expect(p.basename(savedPath), startsWith('2026_06_30_L_'));

      final file = File(savedPath);
      expect(await file.exists(), isTrue);
      expect(await file.readAsBytes(), equals(testBytes));

      // Clean up
      await file.delete();
    });

    test('deleteMealImage handles null, empty, whitespace, and existing files safely', () async {
      final service = ImageProcessingService.instance;

      // Null, empty, whitespace - no throw
      await expectLater(service.deleteMealImage(null), completes);
      await expectLater(service.deleteMealImage(''), completes);
      await expectLater(service.deleteMealImage('   '), completes);

      // Nonexistent file - no throw
      await expectLater(service.deleteMealImage(p.join(tempTestDir.path, 'missing.jpg')), completes);

      // Existing file
      final testFile = File(p.join(tempTestDir.path, 'to_delete.jpg'));
      await testFile.writeAsString('dummy');
      expect(await testFile.exists(), isTrue);

      await service.deleteMealImage(testFile.path);
      expect(await testFile.exists(), isFalse);

      // file:// URI scheme formatted path
      final uriFile = File(p.join(tempTestDir.path, 'uri_delete.jpg'));
      await uriFile.writeAsString('dummy');
      expect(await uriFile.exists(), isTrue);

      final fileUri = uriFile.uri.toString();
      await service.deleteMealImage(fileUri);
      expect(await uriFile.exists(), isFalse);
    });

    test('pruneOldMealPhotos with retentionDays <= 0 returns 0 immediately', () async {
      final service = ImageProcessingService.instance;
      expect(await service.pruneOldMealPhotos(retentionDays: 0), equals(0));
      expect(await service.pruneOldMealPhotos(retentionDays: -5), equals(0));
    });

    test('pruneOldMealPhotos deletes old photos from disk and clears SQLite imagePath', () async {
      final service = ImageProcessingService.instance;
      final dbService = DatabaseService.instance;
      final now = DateTime.now();

      // Create physical files
      final oldFile = File(p.join(tempTestDir.path, 'old_meal.jpg'));
      await oldFile.writeAsString('old_image_bytes');
      expect(await oldFile.exists(), isTrue);

      final recentFile = File(p.join(tempTestDir.path, 'recent_meal.jpg'));
      await recentFile.writeAsString('recent_image_bytes');
      expect(await recentFile.exists(), isTrue);

      final missingPath = p.join(tempTestDir.path, 'already_deleted.jpg');

      // Insert meals in DB
      final oldMeal = Meal(
        id: 'old-1',
        name: 'Comida Antigua',
        date: now.subtract(const Duration(days: 45)),
        imagePath: oldFile.path,
      );

      final recentMeal = Meal(
        id: 'recent-1',
        name: 'Comida Reciente',
        date: now.subtract(const Duration(days: 5)),
        imagePath: recentFile.path,
      );

      final oldMealMissingFile = Meal(
        id: 'old-missing',
        name: 'Comida Sin Archivo Físico',
        date: now.subtract(const Duration(days: 40)),
        imagePath: missingPath,
      );

      await dbService.insertMeal(oldMeal);
      await dbService.insertMeal(recentMeal);
      await dbService.insertMeal(oldMealMissingFile);

      // Prune with 30 days retention
      final deleted = await service.pruneOldMealPhotos(retentionDays: 30);
      expect(deleted, equals(1)); // Only 1 physical file actually existed to be deleted

      // Physical file for old meal should be deleted
      expect(await oldFile.exists(), isFalse);

      // Physical file for recent meal must remain intact
      expect(await recentFile.exists(), isTrue);

      // DB checks
      final updatedOld = await dbService.getMealById('old-1');
      expect(updatedOld!.imagePath, isNull);
      expect(updatedOld.name, equals('Comida Antigua'));

      final updatedMissing = await dbService.getMealById('old-missing');
      expect(updatedMissing!.imagePath, isNull);

      final updatedRecent = await dbService.getMealById('recent-1');
      expect(updatedRecent!.imagePath, equals(recentFile.path));
    });

    test('pruneOldMealPhotos handles file:// URI formatted paths in database', () async {
      final service = ImageProcessingService.instance;
      final dbService = DatabaseService.instance;
      final now = DateTime.now();

      final uriFile = File(p.join(tempTestDir.path, 'uri_meal.jpg'));
      await uriFile.writeAsString('uri_bytes');
      expect(await uriFile.exists(), isTrue);

      final mealWithUri = Meal(
        id: 'meal-uri-1',
        name: 'Comida URI',
        date: now.subtract(const Duration(days: 60)),
        imagePath: uriFile.uri.toString(),
      );

      await dbService.insertMeal(mealWithUri);

      final deleted = await service.pruneOldMealPhotos(retentionDays: 30);
      expect(deleted, equals(1));
      expect(await uriFile.exists(), isFalse);

      final updated = await dbService.getMealById('meal-uri-1');
      expect(updated!.imagePath, isNull);
    });

    test('pruneOldMealPhotos deletes all extra angle files in allImagePaths and clears meal_images', () async {
      await DatabaseSchema.createMealImagesTable(db);
      final service = ImageProcessingService.instance;
      final dbService = DatabaseService.instance;
      final oldDate = DateTime.now().subtract(const Duration(days: 45));

      final p1 = File(p.join(tempTestDir.path, 'angle_1.jpg'))..writeAsStringSync('a1');
      final p2 = File(p.join(tempTestDir.path, 'angle_2.jpg'))..writeAsStringSync('a2');
      final p3 = File(p.join(tempTestDir.path, 'angle_3.jpg'))..writeAsStringSync('a3');

      final oldMultiMeal = Meal(
        id: 'old-multi-1',
        name: 'Bowl Multi',
        date: oldDate,
        imagePath: p1.path,
        extraImagePaths: [p2.path, p3.path],
      );
      await dbService.insertMeal(oldMultiMeal);

      final deleted = await service.pruneOldMealPhotos(retentionDays: 30);
      expect(deleted, equals(3));
      expect(await p1.exists(), isFalse);
      expect(await p2.exists(), isFalse);
      expect(await p3.exists(), isFalse);

      final updated = await dbService.getMealById('old-multi-1');
      expect(updated?.imagePath, isNull);
      expect(updated?.extraImagePaths, isEmpty);
      final rows = await db.query('meal_images', where: 'meal_id = ?', whereArgs: ['old-multi-1']);
      expect(rows, isEmpty);
    });

    test('renameMealImage returns currentPath if file already matches target meal type or does not exist', () async {
      final service = ImageProcessingService.instance;
      final date = DateTime(2026, 9, 10);

      final existingFile = File(p.join(tempTestDir.path, '2026_09_10_B_01.jpg'));
      await existingFile.writeAsString('b1');

      final noopResult = await service.renameMealImage(
        currentPath: existingFile.path,
        newMealType: 'Desayuno',
        date: date,
      );
      expect(noopResult, equals(existingFile.path));

      final nonExistentResult = await service.renameMealImage(
        currentPath: p.join(tempTestDir.path, 'non_existent.jpg'),
        newMealType: 'Desayuno',
      );
      expect(nonExistentResult, equals(p.join(tempTestDir.path, 'non_existent.jpg')));
    });
  });
}
