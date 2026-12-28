import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

/// Persisted entry from the `barcode_cache` SQLite table.
class BarcodeCacheEntry {
  final String barcode;
  final PantryItem? item;
  final String source;
  final bool isNotFound;
  final DateTime cachedAt;
  final DateTime expiresAt;

  const BarcodeCacheEntry({
    required this.barcode,
    this.item,
    required this.source,
    required this.isNotFound,
    required this.cachedAt,
    required this.expiresAt,
  });

  bool isExpiredAt(DateTime now) => !now.isBefore(expiresAt);
}

/// Data Access Object for local-first barcode cache (90d hits, 14d misses).
class BarcodeCacheDao {
  static const Duration hitTtl = Duration(days: 90);
  static const Duration negativeTtl = Duration(days: 14);

  final Future<Database> Function() _getDatabase;

  BarcodeCacheDao(this._getDatabase);

  /// Returns an unexpired cache entry for [barcode], or `null` on miss/expiry.
  Future<BarcodeCacheEntry?> get(String barcode, {DateTime? now}) async {
    final key = barcode.trim();
    if (key.isEmpty) return null;
    final db = await _getDatabase();
    final rows = await db.query(
      'barcode_cache',
      where: 'barcode = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    final clock = (now ?? DateTime.now()).toUtc();
    final expiresAt = DateTime.tryParse(row['expires_at']?.toString() ?? '')?.toUtc();
    final cachedAt = DateTime.tryParse(row['cached_at']?.toString() ?? '')?.toUtc() ?? clock;
    if (expiresAt == null || !clock.isBefore(expiresAt)) {
      return null;
    }

    final isNotFound = row['is_not_found'] == 1 || row['is_not_found'] == true;
    PantryItem? item;
    if (!isNotFound) {
      final rawJson = row['payload_json']?.toString();
      if (rawJson != null && rawJson.isNotEmpty) {
        try {
          final decoded = json.decode(rawJson);
          if (decoded is Map) {
            item = PantryItem.fromJson(Map<String, dynamic>.from(decoded));
          }
        } catch (_) {}
      }
      item ??= PantryItem(
        name: row['product_name']?.toString() ?? 'Alimento escaneado',
        brand: row['brand']?.toString(),
        category: row['category']?.toString(),
        calories: (row['calories'] as num?)?.toDouble() ?? 0.0,
        protein: (row['protein'] as num?)?.toDouble() ?? 0.0,
        carbs: (row['carbs'] as num?)?.toDouble() ?? 0.0,
        fat: (row['fat'] as num?)?.toDouble() ?? 0.0,
        fiber: (row['fiber'] as num?)?.toDouble() ?? 0.0,
        sodium: (row['sodium'] as num?)?.toDouble() ?? 0.0,
        sugar: (row['sugar'] as num?)?.toDouble() ?? 0.0,
        servingSize: (row['serving_size'] as num?)?.toDouble() ?? 100.0,
        servingUnit: row['serving_unit']?.toString() ?? 'g',
        barcode: key,
      );
    }

    return BarcodeCacheEntry(
      barcode: key,
      item: item,
      source: row['source']?.toString() ?? 'openFoodFacts',
      isNotFound: isNotFound,
      cachedAt: cachedAt,
      expiresAt: expiresAt,
    );
  }

  /// Stores a resolved product in `barcode_cache` for [ttl] (default 90 days).
  Future<void> putItem(
    String barcode,
    PantryItem item, {
    required String source,
    Duration ttl = hitTtl,
    DateTime? now,
  }) async {
    final key = barcode.trim();
    if (key.isEmpty) return;
    final clock = (now ?? DateTime.now()).toUtc();
    final expires = clock.add(ttl);
    final normalized = item.barcode == key ? item : item.copyWith(barcode: key);

    final db = await _getDatabase();
    await db.insert(
      'barcode_cache',
      {
        'barcode': key,
        'product_name': normalized.name,
        'brand': normalized.brand,
        'category': normalized.category,
        'calories': normalized.calories,
        'protein': normalized.protein,
        'carbs': normalized.carbs,
        'fat': normalized.fat,
        'fiber': normalized.fiber,
        'sodium': normalized.sodium,
        'sugar': normalized.sugar,
        'serving_size': normalized.servingSize,
        'serving_unit': normalized.servingUnit,
        'payload_json': json.encode(normalized.toJson()),
        'source': source,
        'is_not_found': 0,
        'cached_at': clock.toIso8601String(),
        'expires_at': expires.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Stores a negative cache entry (not found) for [ttl] (default 14 days).
  Future<void> putNotFound(
    String barcode, {
    String source = 'none',
    Duration ttl = negativeTtl,
    DateTime? now,
  }) async {
    final key = barcode.trim();
    if (key.isEmpty) return;
    final clock = (now ?? DateTime.now()).toUtc();
    final expires = clock.add(ttl);

    final db = await _getDatabase();
    await db.insert(
      'barcode_cache',
      {
        'barcode': key,
        'product_name': null,
        'brand': null,
        'category': null,
        'calories': 0.0,
        'protein': 0.0,
        'carbs': 0.0,
        'fat': 0.0,
        'fiber': 0.0,
        'sodium': 0.0,
        'sugar': 0.0,
        'serving_size': 100.0,
        'serving_unit': 'g',
        'payload_json': null,
        'source': source,
        'is_not_found': 1,
        'cached_at': clock.toIso8601String(),
        'expires_at': expires.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Deletes a single cached barcode entry.
  Future<int> delete(String barcode) async {
    final db = await _getDatabase();
    return db.delete('barcode_cache', where: 'barcode = ?', whereArgs: [barcode.trim()]);
  }

  /// Removes all expired rows from `barcode_cache`.
  Future<int> pruneExpired({DateTime? now}) async {
    final db = await _getDatabase();
    final cutoff = (now ?? DateTime.now()).toUtc().toIso8601String();
    return db.delete('barcode_cache', where: 'expires_at <= ?', whereArgs: [cutoff]);
  }
}
