import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/database/daos/barcode_cache_dao.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_locator.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/services/nutrition/open_food_facts_service.dart';
import 'package:food_tracker/core/services/nutrition/usda_food_data_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

enum BarcodeSource {
  local,
  usda,
  openFoodFacts,
}

class BarcodeLookupResult {
  final PantryItem item;
  final BarcodeSource source;

  const BarcodeLookupResult({
    required this.item,
    required this.source,
  });
}

class BarcodeLookupService {
  static BarcodeLookupService _instance = BarcodeLookupService._();
  static BarcodeLookupService get instance => _instance;
  static final RegExp _nonDigits = RegExp(r'[^0-9]');

  final SecureStorageService _secureStorage;
  final UsdaFoodDataService _usdaService;
  final OpenFoodFactsService _offService;
  final IDatabaseService _databaseService;
  final DateTime Function() _clock;

  BarcodeLookupService._({
    SecureStorageService? secureStorage,
    UsdaFoodDataService? usdaService,
    OpenFoodFactsService? offService,
    IDatabaseService? databaseService,
    DateTime Function()? clock,
  })  : _secureStorage = secureStorage ?? resolveService<SecureStorageService>(() => SecureStorageService.instance),
        _usdaService = usdaService ?? resolveService<UsdaFoodDataService>(() => UsdaFoodDataService.instance),
        _offService = offService ?? resolveService<OpenFoodFactsService>(() => OpenFoodFactsService.instance),
        _databaseService = databaseService ?? resolveService<IDatabaseService>(() => DatabaseService.instance),
        _clock = clock ?? DateTime.now;

  @visibleForTesting
  static void setMockInstance(BarcodeLookupService mockService) {
    _instance = mockService;
  }

  @visibleForTesting
  static void resetInstance() {
    _instance = BarcodeLookupService._();
  }

  @visibleForTesting
  factory BarcodeLookupService.custom({
    required SecureStorageService secureStorage,
    required UsdaFoodDataService usdaService,
    required OpenFoodFactsService offService,
    IDatabaseService? databaseService,
    DateTime Function()? clock,
  }) {
    return BarcodeLookupService._(
      secureStorage: secureStorage,
      usdaService: usdaService,
      offService: offService,
      databaseService: databaseService,
      clock: clock,
    );
  }

  BarcodeCacheDao get _cacheDao => BarcodeCacheDao(() => _databaseService.database);

  /// Resolves barcode using cascading fallback:
  /// 0. Local `pantry_items` cache in SQLite (zero network traffic).
  /// 0b. Local `barcode_cache` table in SQLite (90d hits, 14d negative cache).
  /// 1. USDA FoodData Central (if API key override or stored key is present).
  /// 2. Open Food Facts (if USDA key absent, item not found, 429 quota, or error).
  Future<PantryItem?> lookupBarcode(String rawBarcode, {String? usdaApiKeyOverride}) async {
    final result = await lookupBarcodeDetailed(rawBarcode, usdaApiKeyOverride: usdaApiKeyOverride);
    return result?.item;
  }

  /// Returns both the resolved PantryItem and the originating source.
  Future<BarcodeLookupResult?> lookupBarcodeDetailed(
    String rawBarcode, {
    String? usdaApiKeyOverride,
  }) async {
    final sanitized = rawBarcode.replaceAll(_nonDigits, '').trim();
    if (sanitized.isEmpty) return null;

    // Step 0: Check local pantry_items table before any network request.
    final localItem = await _lookupLocalByBarcode(sanitized);
    if (localItem != null) {
      debugPrint('BarcodeLookupService: Resolved $sanitized via local pantry cache');
      return BarcodeLookupResult(item: localItem, source: BarcodeSource.local);
    }

    // Step 0b: Check persistent barcode_cache table (hits & negative cache).
    final cached = await _readBarcodeCache(sanitized);
    if (cached != null) {
      if (cached.isNotFound) {
        debugPrint('BarcodeLookupService: Negative cache hit for $sanitized');
        return null;
      }
      final cachedItem = cached.item;
      if (cachedItem != null) {
        debugPrint('BarcodeLookupService: Cache hit for $sanitized (${cached.source})');
        return BarcodeLookupResult(
          item: cachedItem,
          source: _parseSource(cached.source),
        );
      }
    }

    var encounteredNetworkError = false;

    // Step 1: USDA FoodData Central (if override or stored API key present).
    final rawKey = usdaApiKeyOverride?.trim();
    final usdaApiKey = (rawKey != null && rawKey.isNotEmpty)
        ? rawKey
        : await _secureStorage.getUsdaApiKey();
    if (usdaApiKey != null && usdaApiKey.trim().isNotEmpty) {
      try {
        final usdaItem = await _usdaService.fetchProductByBarcode(
          sanitized,
          apiKey: usdaApiKey.trim(),
        );
        if (usdaItem != null) {
          final normalized = usdaItem.barcode == sanitized ? usdaItem : usdaItem.copyWith(barcode: sanitized);
          await _saveCacheHit(sanitized, normalized, BarcodeSource.usda);
          debugPrint('BarcodeLookupService: Resolved $sanitized via USDA FDC');
          return BarcodeLookupResult(item: normalized, source: BarcodeSource.usda);
        }
      } catch (e) {
        encounteredNetworkError = true;
        debugPrint('BarcodeLookupService: USDA lookup failed ($e), falling back to Open Food Facts');
      }
    }

    // Step 2: Open Food Facts fallback.
    try {
      final offItem = await _offService.fetchProductByBarcode(sanitized);
      if (offItem != null) {
        final normalized = offItem.barcode == sanitized ? offItem : offItem.copyWith(barcode: sanitized);
        await _saveCacheHit(sanitized, normalized, BarcodeSource.openFoodFacts);
        debugPrint('BarcodeLookupService: Resolved $sanitized via Open Food Facts');
        return BarcodeLookupResult(item: normalized, source: BarcodeSource.openFoodFacts);
      }
    } catch (e) {
      encounteredNetworkError = true;
      debugPrint('BarcodeLookupService: Open Food Facts lookup failed ($e)');
    }

    // Step 3: Cache negative lookup only when upstream checks succeeded without errors.
    if (!encounteredNetworkError) {
      await _saveCacheMiss(sanitized);
    }

    return null;
  }

  BarcodeSource _parseSource(String source) {
    switch (source) {
      case 'usda':
        return BarcodeSource.usda;
      case 'local':
        return BarcodeSource.local;
      default:
        return BarcodeSource.openFoodFacts;
    }
  }

  Future<BarcodeCacheEntry?> _readBarcodeCache(String sanitizedBarcode) async {
    try {
      return await _cacheDao.get(sanitizedBarcode, now: _clock());
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCacheHit(String barcode, PantryItem item, BarcodeSource source) async {
    try {
      await _cacheDao.putItem(barcode, item, source: source.name, now: _clock());
    } catch (_) {}
  }

  Future<void> _saveCacheMiss(String barcode) async {
    try {
      await _cacheDao.putNotFound(barcode, now: _clock());
    } catch (_) {}
  }

  Future<PantryItem?> _lookupLocalByBarcode(String sanitizedBarcode) async {
    try {
      final db = await _databaseService.database;
      final rows = await db.query(
        'pantry_items',
        where: 'barcode = ?',
        whereArgs: [sanitizedBarcode],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return PantryItem.fromSqliteMap(rows.first);
    } catch (e) {
      debugPrint('BarcodeLookupService: Local pantry lookup skipped ($e)');
      return null;
    }
  }
}
