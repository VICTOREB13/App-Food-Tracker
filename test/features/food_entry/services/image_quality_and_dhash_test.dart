import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/food_entry/widgets/duplicate_meal_dialog.dart';

img.Image _solidImage(int w, int h, int r, int g, int b) {
  final image = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      image.setPixelRgb(x, y, r, g, b);
    }
  }
  return image;
}

img.Image _checkerboardImage(int w, int h, {int cell = 8, bool invert = false}) {
  final image = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final isLight = (((x ~/ cell) + (y ~/ cell)) % 2 == 0) ^ invert;
      final v = isLight ? 230 : 30;
      image.setPixelRgb(x, y, v, v, v);
    }
  }
  return image;
}

img.Image _gradientImage(int w, int h, {bool reverse = false}) {
  final image = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final v = ((reverse ? (w - 1 - x) : x) * 255 ~/ (w - 1)).clamp(0, 255);
      image.setPixelRgb(x, y, v, v, v);
    }
  }
  return image;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  group('ImageQualityAnalyzer & dHash Tests', () {
    test('detects low resolution and blur while never blocking dark legitimate foods', () {
      final smallDark = _solidImage(120, 120, 18, 12, 10); // coffee / dark beans / chocolate
      final report = ImageQualityAnalyzer.analyzeImage(smallDark);

      expect(report.isLowResolution, isTrue);
      expect(report.isBlurry, isTrue);
      expect(report.isDark, isTrue);
      expect(report.hasSoftWarning, isTrue);
      expect(report.isBlocked, isFalse);
      expect(report.warningCodes, containsAll(['low_resolution', 'blurry', 'dark']));
    });

    test('distinguishes sharp textured image from overexposed flat white image', () {
      final sharp = _checkerboardImage(400, 400);
      final sharpReport = ImageQualityAnalyzer.analyzeImage(sharp);
      expect(sharpReport.isLowResolution, isFalse);
      expect(sharpReport.isBlurry, isFalse);
      expect(sharpReport.isOverexposed, isFalse);
      expect(sharpReport.isDark, isFalse);
      expect(sharpReport.hasSoftWarning, isFalse);
      expect(sharpReport.blurScore, greaterThan(ImageQualityAnalyzer.blurVarianceThreshold));

      final bright = _solidImage(400, 400, 252, 252, 252);
      final brightReport = ImageQualityAnalyzer.analyzeImage(bright);
      expect(brightReport.isOverexposed, isTrue);
      expect(brightReport.isBlocked, isFalse);
    });

    test('computes deterministic 16-char lowercase hex dHash and accurate Hamming distance', () {
      final g1 = _gradientImage(320, 240);
      final g1Resized = _gradientImage(640, 480);
      final gReversed = _gradientImage(320, 240, reverse: true);

      final h1 = ImageQualityAnalyzer.computeDHash(g1);
      final h1Resized = ImageQualityAnalyzer.computeDHash(g1Resized);
      final hRev = ImageQualityAnalyzer.computeDHash(gReversed);

      expect(h1, matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(ImageQualityAnalyzer.hammingDistance(h1, h1Resized), equals(0));
      expect(ImageQualityAnalyzer.hammingDistance(h1, hRev), equals(64));
      expect(ImageQualityAnalyzer.hammingDistance('0000000000000000', '000000000000000f'), equals(4));
      expect(ImageQualityAnalyzer.hammingDistance('bad', h1), equals(65));
      expect(ImageQualityAnalyzer.hammingDistance(null, h1), equals(65));
    });

    test('compressAndAnalyze decodes once and returns quality report alongside JPEG bytes', () {
      final encoded = Uint8List.fromList(img.encodePng(_checkerboardImage(320, 320)));
      final out = ImageQualityAnalyzer.compressAndAnalyze(encoded, targetMaxDimension: 256, quality: 80);

      expect(out.quality, isNotNull);
      expect(out.quality!.width, equals(320));
      expect(out.quality!.dHash, matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(out.bytes.length, greaterThan(2));
      expect(out.bytes[0], equals(0xFF));
      expect(out.bytes[1], equals(0xD8));
    });

    test('findSimilarMealByDhash matches indexed SQLite rows within Hamming threshold', () async {
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(version: 1, singleInstance: false, onCreate: (d, _) => DatabaseSchema.createAllTables(d)),
      );
      DatabaseService.instance.setDatabaseForTesting(db);
      addTearDown(() async => DatabaseService.instance.closeForTesting());

      final now = DateTime.now();
      await DatabaseService.instance.upsertMeal(Meal(
        id: 'm-exact', name: 'Arepa con queso', mealType: 'Desayuno', date: now.subtract(const Duration(days: 1)),
        imageDhash: '00ff00ff00ff00ff', calories: 380, protein: 16, carbs: 42, fat: 14,
      ));
      await DatabaseService.instance.upsertMeal(Meal(
        id: 'm-far', name: 'Pasta', mealType: 'Cena', date: now.subtract(const Duration(days: 1)),
        imageDhash: 'ff00ff00ff00ff00', calories: 600, protein: 20, carbs: 80, fat: 18,
      ));

      // Exact match (distance 0)
      final exact = await DatabaseService.instance.findSimilarMealByDhash('00ff00ff00ff00ff', maxHamming: 6);
      expect(exact, isNotNull);
      expect(exact!.meal.id, equals('m-exact'));
      expect(exact.distance, equals(0));

      // 2-bit diff match (distance 2 <= 6)
      final near = await DatabaseService.instance.findSimilarMealByDhash('00ff00ff00ff00fc', maxHamming: 6);
      expect(near, isNotNull);
      expect(near!.meal.id, equals('m-exact'));
      expect(near.distance, equals(2));

      // Outside threshold (no match)
      final miss = await DatabaseService.instance.findSimilarMealByDhash('0f0f0f0f0f0f0f0f', maxHamming: 6);
      expect(miss, isNull);

      // Clone for 0-token reuse preserves nutrition and sets new date/mealType
      final reused = cloneMealForReuse(
        exact.meal,
        date: now,
        mealType: 'Cena',
        imageDhash: '00ff00ff00ff00fc',
      );
      expect(reused.id, isNot(equals(exact.meal.id)));
      expect(reused.mealType, equals('Cena'));
      expect(reused.calories, equals(380));
      expect(reused.imageDhash, equals('00ff00ff00ff00fc'));
    });
  });
}
