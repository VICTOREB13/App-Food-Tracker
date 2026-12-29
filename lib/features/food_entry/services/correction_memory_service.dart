import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/database/daos/correction_memory_dao.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/features/food_entry/models/correction_memory_entry.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';

export 'package:food_tracker/features/food_entry/models/correction_memory_entry.dart';

/// Local-first correction memory backed by SQLite `food_correction_memory` (Welford algorithm)
/// with one-time lazy migration from legacy `SharedPreferences` (`correction_memory_v1`).
class CorrectionMemoryService {
  static const String storageKey = 'correction_memory_v1';
  static const int maxEntries = 20;
  static const double minRelativeChange = 0.10;
  static const double minGrams = 0.1;
  static const int minCountForPrompt = 2;
  static final RegExp _nonAlphaNum = RegExp(r'[^a-z0-9\s]+');
  static final RegExp _multiSpace = RegExp(r'\s+');

  static CorrectionMemoryService _instance = CorrectionMemoryService();
  static CorrectionMemoryService get instance => _instance;

  @visibleForTesting
  static void setMockInstance(CorrectionMemoryService mock) => _instance = mock;
  @visibleForTesting
  static void resetInstance() => _instance = CorrectionMemoryService();

  final SharedPreferences? _prefsOverride;
  final IDatabaseService? _dbOverride;
  final DateTime Function() _clock;
  bool _migratedLegacyPrefs = false;

  CorrectionMemoryService({
    SharedPreferences? prefs,
    IDatabaseService? databaseService,
    DateTime Function()? clock,
  })  : _prefsOverride = prefs,
        _dbOverride = databaseService,
        _clock = clock ?? DateTime.now;

  bool get _usePrefsOnly => _prefsOverride != null && _dbOverride == null;
  CorrectionMemoryDao get _dao => CorrectionMemoryDao(() => (_dbOverride ?? resolveService<IDatabaseService>(() => DatabaseService.instance)).database);
  Future<SharedPreferences> _getPrefs() async => _prefsOverride ?? await SharedPreferences.getInstance();

  /// Normalizes a food label into a case- and diacritic-insensitive lookup key.
  static String normalizeKey(String raw) {
    var value = raw.trim().toLowerCase();
    if (value.isEmpty) return '';
    const replacements = <String, String>{
      'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a', 'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e',
      'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i', 'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o',
      'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u', 'ñ': 'n', 'ç': 'c',
    };
    replacements.forEach((src, dst) => value = value.replaceAll(src, dst));
    return value.replaceAll(_nonAlphaNum, ' ').replaceAll(_multiSpace, ' ').trim();
  }

  static double _roundGrams(double grams) =>
      grams < 10.0 ? double.parse(grams.toStringAsFixed(2)) : double.parse(grams.toStringAsFixed(1));

  Future<void> _migrateLegacyPrefsIfNeeded() async {
    if (_usePrefsOnly || _migratedLegacyPrefs) return;
    _migratedLegacyPrefs = true;
    try {
      final prefs = await _getPrefs();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final dao = _dao;
      for (final item in decoded) {
        final parsed = CorrectionMemoryEntry.fromJson(item);
        if (parsed == null || await dao.getByKey(parsed.normalizedKey) != null) continue;
        await dao.upsert(FoodCorrectionRecord(
          normalizedKey: parsed.normalizedKey, displayName: parsed.name,
          avgGrams: parsed.avgGrams, m2: parsed.m2, count: parsed.count,
          kcalPer100g: parsed.kcalPer100g, proteinPer100g: parsed.proteinPer100g,
          carbsPer100g: parsed.carbsPer100g, fatPer100g: parsed.fatPer100g,
          fiberPer100g: parsed.fiberPer100g, sodiumPer100g: parsed.sodiumPer100g,
          sugarPer100g: parsed.sugarPer100g, updatedAt: parsed.updatedAtIso,
        ));
      }
      await prefs.remove(storageKey);
    } catch (_) {}
  }

  /// Looks up a single correction entry by normalized food [name].
  Future<CorrectionMemoryEntry?> lookupByName(String name) async {
    final key = normalizeKey(name);
    if (key.isEmpty) return null;
    if (_usePrefsOnly) {
      for (final e in await getEntries()) {
        if (e.normalizedKey == key) return e;
      }
      return null;
    }
    try {
      await _migrateLegacyPrefsIfNeeded();
      final record = await _dao.getByKey(key);
      return record == null ? null : CorrectionMemoryEntry.fromRecord(record);
    } catch (_) {
      return null;
    }
  }

  /// Loads persisted entries sorted by most recently updated first.
  Future<List<CorrectionMemoryEntry>> getEntries() async {
    if (_usePrefsOnly) return _getPrefsEntries();
    try {
      await _migrateLegacyPrefsIfNeeded();
      return (await _dao.getAll(limit: maxEntries)).map(CorrectionMemoryEntry.fromRecord).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<CorrectionMemoryEntry>> _getPrefsEntries() async {
    try {
      final raw = (await _getPrefs()).getString(storageKey);
      if (raw == null || raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final entries = <CorrectionMemoryEntry>[];
      for (final item in decoded) {
        final parsed = CorrectionMemoryEntry.fromJson(item);
        if (parsed != null) entries.add(parsed);
      }
      entries.sort((a, b) => b.updatedAtIso.compareTo(a.updatedAtIso));
      return entries;
    } catch (_) {
      return const [];
    }
  }

  /// Records a manual gram adjustment using Welford's online algorithm if delta >= 10%.
  Future<bool> recordCorrection(String name, double originalGrams, double correctedGrams) async {
    if (!originalGrams.isFinite || !correctedGrams.isFinite || originalGrams <= 0 || correctedGrams < minGrams) {
      return false;
    }
    if ((correctedGrams - originalGrams).abs() / originalGrams < minRelativeChange) return false;
    final displayName = CorrectionMemoryEntry.sanitizeDisplayName(name);
    final key = normalizeKey(displayName);
    if (displayName.isEmpty || key.isEmpty) return false;
    final nowIso = _clock().toUtc().toIso8601String();
    if (_usePrefsOnly) return _recordPrefsCorrection(displayName, key, correctedGrams, nowIso);
    try {
      await _migrateLegacyPrefsIfNeeded();
      final dao = _dao;
      final existing = await dao.getByKey(key);
      final nextCount = (existing?.count ?? 0) + 1;
      final prevMean = existing?.avgGrams ?? 0.0;
      final delta = correctedGrams - prevMean;
      final nextMean = existing == null ? correctedGrams : prevMean + (delta / nextCount);
      final nextM2 = existing == null ? 0.0 : existing.m2 + delta * (correctedGrams - nextMean);
      await dao.upsert(FoodCorrectionRecord(
        normalizedKey: key, displayName: displayName, avgGrams: _roundGrams(nextMean),
        m2: math.max(0.0, nextM2), count: nextCount,
        kcalPer100g: existing?.kcalPer100g, proteinPer100g: existing?.proteinPer100g,
        carbsPer100g: existing?.carbsPer100g, fatPer100g: existing?.fatPer100g,
        fiberPer100g: existing?.fiberPer100g, sodiumPer100g: existing?.sodiumPer100g,
        sugarPer100g: existing?.sugarPer100g, updatedAt: nowIso,
      ));
      await dao.pruneToMaxEntries(maxEntries);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Stores user-verified per-100g nutrient density for [name].
  Future<bool> recordVerifiedDensity({
    required String name, required double kcalPer100g, required double proteinPer100g,
    required double carbsPer100g, required double fatPer100g,
    double fiberPer100g = 0.0, double sodiumPer100g = 0.0, double sugarPer100g = 0.0,
    double? defaultGrams,
  }) async {
    final displayName = CorrectionMemoryEntry.sanitizeDisplayName(name);
    final key = normalizeKey(displayName);
    if (displayName.isEmpty || key.isEmpty || !kcalPer100g.isFinite || kcalPer100g < 0) return false;
    final nowIso = _clock().toUtc().toIso8601String();
    final safeGrams = (defaultGrams != null && defaultGrams.isFinite && defaultGrams >= minGrams) ? defaultGrams : 100.0;
    try {
      await _migrateLegacyPrefsIfNeeded();
      final dao = _dao;
      final existing = await dao.getByKey(key);
      await dao.upsert(FoodCorrectionRecord(
        normalizedKey: key, displayName: displayName, avgGrams: existing?.avgGrams ?? _roundGrams(safeGrams),
        m2: existing?.m2 ?? 0.0, count: existing?.count ?? 1,
        kcalPer100g: kcalPer100g, proteinPer100g: proteinPer100g, carbsPer100g: carbsPer100g,
        fatPer100g: fatPer100g, fiberPer100g: fiberPer100g, sodiumPer100g: sodiumPer100g,
        sugarPer100g: sugarPer100g, updatedAt: nowIso,
      ));
      await dao.pruneToMaxEntries(maxEntries);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Auto-applies verified per-100g density to [item] while preserving `item.estimatedGrams`.
  Future<FoodItem> applyVerifiedDensity(FoodItem item) async {
    final entry = await lookupByName(item.name);
    if (entry == null || !entry.hasVerifiedDensity || item.estimatedGrams <= 0) return item;
    final ratio = item.estimatedGrams / 100.0;
    return item.copyWith(
      calories: entry.kcalPer100g! * ratio,
      protein: (entry.proteinPer100g ?? 0.0) * ratio,
      carbs: (entry.carbsPer100g ?? 0.0) * ratio,
      fat: (entry.fatPer100g ?? 0.0) * ratio,
      fiber: (entry.fiberPer100g ?? 0.0) * ratio,
      sodium: (entry.sodiumPer100g ?? 0.0) * ratio,
      sugar: (entry.sugarPer100g ?? 0.0) * ratio,
    );
  }

  Future<bool> _recordPrefsCorrection(String displayName, String key, double correctedGrams, String nowIso) async {
    final current = List<CorrectionMemoryEntry>.from(await _getPrefsEntries());
    final idx = current.indexWhere((e) => e.normalizedKey == key);
    if (idx >= 0) {
      final ex = current.removeAt(idx);
      final n = ex.count + 1;
      final d = correctedGrams - ex.avgGrams;
      final mean = ex.avgGrams + (d / n);
      final m2 = ex.m2 + d * (correctedGrams - mean);
      current.add(CorrectionMemoryEntry(name: displayName, normalizedKey: key, avgGrams: _roundGrams(mean), m2: math.max(0.0, m2), count: n, updatedAtIso: nowIso));
    } else {
      current.add(CorrectionMemoryEntry(name: displayName, normalizedKey: key, avgGrams: _roundGrams(correctedGrams), count: 1, updatedAtIso: nowIso));
    }
    current.sort((a, b) => b.updatedAtIso.compareTo(a.updatedAtIso));
    final capped = current.length > maxEntries ? current.sublist(0, maxEntries) : current;
    return (await _getPrefs()).setString(storageKey, jsonEncode(capped.map((e) => e.toJson()).toList(growable: false)));
  }

  /// Builds a compact 1–[maxItems] line reference block for entries seen at least twice.
  Future<String> buildPromptContext({String language = 'es', int maxItems = 5}) async {
    if (maxItems <= 0) return '';
    final eligible = (await getEntries()).where((e) => e.count >= minCountForPrompt).toList();
    if (eligible.isEmpty) return '';
    eligible.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : b.updatedAtIso.compareTo(a.updatedAtIso);
    });
    final isEn = language.toLowerCase().startsWith('en');
    final buffer = StringBuffer(isEn
        ? 'Past user portion adjustments (reference only; prioritize the current photo):'
        : 'Referencias previas de porciones ajustadas (solo guía; prioriza la foto actual):');
    for (final entry in eligible.take(maxItems)) {
      final safeName = CorrectionMemoryEntry.sanitizeDisplayName(entry.name);
      if (safeName.isEmpty) continue;
      final grams = entry.avgGrams.round();
      buffer.write(isEn ? '\n- $safeName: ~$grams g (adjusted ${entry.count}x)' : '\n- $safeName: ~$grams g (ajustado ${entry.count}x)');
    }
    return buffer.toString();
  }

  /// Deletes all saved correction history for privacy/reset.
  Future<void> clear() async {
    if (_usePrefsOnly) {
      await (await _getPrefs()).remove(storageKey);
      return;
    }
    try {
      await _dao.clear();
    } catch (_) {}
    try {
      await (await _getPrefs()).remove(storageKey);
    } catch (_) {}
  }
}
