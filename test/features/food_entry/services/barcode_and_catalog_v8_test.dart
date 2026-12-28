import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/adapters/nutrition_catalog_adapter.dart';
import 'package:food_tracker/core/database/daos/barcode_cache_dao.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/services/nutrition/open_food_facts_service.dart';
import 'package:food_tracker/core/services/nutrition/usda_food_data_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/services/barcode_lookup_service.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

class _StubDbService extends Fake implements IDatabaseService {
  final Database db;
  _StubDbService(this.db);
  @override
  Future<Database> get database async => db;
}

class _StubStorage extends Fake implements SecureStorageService {
  String? key;
  @override
  Future<String?> getUsdaApiKey() async => key;
}

class _StubUsda extends Fake implements UsdaFoodDataService {
  int calls = 0;
  PantryItem? item;
  Exception? error;
  @override
  Future<PantryItem?> fetchProductByBarcode(String barcode, {String? apiKey}) async {
    calls++;
    if (error != null) throw error!;
    return item;
  }
}

class _StubOff extends Fake implements OpenFoodFactsService {
  int calls = 0;
  PantryItem? item;
  Exception? error;
  @override
  Future<PantryItem?> fetchProductByBarcode(String barcode) async {
    calls++;
    if (error != null) throw error!;
    return item;
  }
}

class _MockHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  _MockHttpClient(this.handler);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);
}

Future<Database> _openBarcodeDb() async {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 8,
      singleInstance: false,
      onCreate: (db, _) => DatabaseSchema.createAllTables(db),
    ),
  );
}

void main() {
  group('OpenFoodFactsService & Barcode Cache S2 Tests', () {
    test('fetchProductByBarcode preserves barcode, brand, fiber, sodium, and sugar', () async {
      final client = _MockHttpClient((_) async {
        final body = json.encode({
          'status': 1,
          'product': {
            'code': '7501055300075',
            'product_name_es': 'Yogur Natural',
            'brands': 'Danone',
            'categories': 'Lácteos, Yogures',
            'nutriments': {
              'energy-kcal_100g': 65,
              'proteins_100g': 4.2,
              'carbohydrates_100g': 5.0,
              'fat_100g': 3.1,
              'fiber_100g': 1.5,
              'sodium_100g': 0.08,
              'sugars_100g': 4.8,
            },
          },
        });
        return http.StreamedResponse(Stream.value(utf8.encode(body)), 200);
      });

      final service = OpenFoodFactsService.withClient(client);
      final item = await service.fetchProductByBarcode('7501055300075');

      expect(item, isNotNull);
      expect(item!.barcode, equals('7501055300075'));
      expect(item.brand, equals('Danone'));
      expect(item.fiber, equals(1.5));
      expect(item.sodium, closeTo(80.0, 0.001));
      expect(item.sugar, equals(4.8));
    });

    test('BarcodeLookupService auto-saves hits (90d) and negative misses (14d)', () async {
      final db = await _openBarcodeDb();
      addTearDown(db.close);
      var now = DateTime.utc(2026, 12, 1, 10, 0);
      final storage = _StubStorage();
      final usda = _StubUsda();
      final off = _StubOff()
        ..item = PantryItem(name: 'Granola', brand: 'Fit', calories: 420, fiber: 7, sodium: 120, sugar: 9);

      final service = BarcodeLookupService.custom(
        secureStorage: storage,
        usdaService: usda,
        offService: off,
        databaseService: _StubDbService(db),
        clock: () => now,
      );

      final first = await service.lookupBarcodeDetailed('750-123456');
      expect(first?.source, equals(BarcodeSource.openFoodFacts));
      expect(first?.item.barcode, equals('750123456'));
      expect(off.calls, equals(1));

      // Second lookup hits barcode_cache with zero network traffic.
      final second = await service.lookupBarcodeDetailed('750123456');
      expect(second?.item.name, equals('Granola'));
      expect(second?.item.fiber, equals(7.0));
      expect(off.calls, equals(1));

      // Negative cache hit suppresses repeat upstream queries.
      off.item = null;
      expect(await service.lookupBarcode('000000111'), isNull);
      expect(off.calls, equals(2));
      expect(await service.lookupBarcode('000000111'), isNull);
      expect(off.calls, equals(2));

      // After negative TTL expires, upstream is queried again.
      now = now.add(BarcodeCacheDao.negativeTtl);
      expect(await service.lookupBarcode('000000111'), isNull);
      expect(off.calls, equals(3));
    });

    test('NutritionCatalogAdapter uses local pantry/cache even when apiKey is non-empty', () async {
      final db = await _openBarcodeDb();
      addTearDown(db.close);
      await db.insert('pantry_items', {
        'id': 'p-local',
        'name': 'Leche Local',
        'barcode': '7509999888877',
        'calories': 60.0,
        'protein': 3.2,
        'carbs': 4.8,
        'fat': 3.0,
      });

      final usda = _StubUsda();
      final off = _StubOff();
      final lookup = BarcodeLookupService.custom(
        secureStorage: _StubStorage(),
        usdaService: usda,
        offService: off,
        databaseService: _StubDbService(db),
      );
      final adapter = NutritionCatalogAdapter(
        barcodeLookupService: lookup,
        usdaService: usda,
        offService: off,
      );

      final result = await adapter.lookupBarcode('7509999888877', apiKey: 'NON_EMPTY_KEY');
      expect(result?.source, equals(BarcodeSource.local));
      expect(result?.item.name, equals('Leche Local'));
      expect(usda.calls, equals(0));
      expect(off.calls, equals(0));
    });

    test('BarcodeLookupService does not negative-cache transient network errors', () async {
      final db = await _openBarcodeDb();
      addTearDown(db.close);
      final off = _StubOff()..error = Exception('Timeout');
      final service = BarcodeLookupService.custom(
        secureStorage: _StubStorage(),
        usdaService: _StubUsda(),
        offService: off,
        databaseService: _StubDbService(db),
      );

      expect(await service.lookupBarcode('444555666'), isNull);
      expect(off.calls, equals(1));
      final cacheRow = await BarcodeCacheDao(() async => db).get('444555666');
      expect(cacheRow, isNull);
    });
  });
}
