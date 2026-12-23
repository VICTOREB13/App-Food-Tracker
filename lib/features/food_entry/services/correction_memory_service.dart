import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted record summarizing repeated user gram corrections for one food item.
@immutable
class CorrectionMemoryEntry {
  final String name;
  final String normalizedKey;
  final double avgGrams;
  final int count;
  final String updatedAtIso;

  const CorrectionMemoryEntry({
    required this.name,
    required this.normalizedKey,
    required this.avgGrams,
    required this.count,
    required this.updatedAtIso,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'normalizedKey': normalizedKey,
        'avgGrams': avgGrams,
        'count': count,
        'updatedAtIso': updatedAtIso,
      };

  static CorrectionMemoryEntry? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final name = CorrectionMemoryService._sanitizeDisplayName(raw['name']?.toString() ?? '');
    final key = raw['normalizedKey']?.toString().trim() ?? '';
    final avgRaw = raw['avgGrams'];
    final countRaw = raw['count'];
    final updated = raw['updatedAtIso']?.toString().trim() ?? '';
    final avg = avgRaw is num ? avgRaw.toDouble() : double.tryParse('$avgRaw');
    final count = countRaw is num ? countRaw.toInt() : int.tryParse('$countRaw');

    if (name.isEmpty ||
        key.isEmpty ||
        avg == null ||
        !avg.isFinite ||
        avg <= 0 ||
        count == null ||
        count <= 0) {
      return null;
    }

    return CorrectionMemoryEntry(
      name: name,
      normalizedKey: key,
      avgGrams: avg,
      count: count,
      updatedAtIso: updated,
    );
  }
}

/// Local-first `SharedPreferences` store capturing repeated manual gram adjustments.
///
/// Capped at [maxEntries] items and ignores tiny edits below [minRelativeChange].
class CorrectionMemoryService {
  static const String storageKey = 'correction_memory_v1';
  static const int maxEntries = 20;
  static const double minRelativeChange = 0.10;
  static const double minGrams = 0.1;
  static const int minCountForPrompt = 2;
  static const int _maxNameLength = 80;

  static final CorrectionMemoryService instance = CorrectionMemoryService();

  final SharedPreferences? _prefsOverride;
  final DateTime Function() _clock;

  CorrectionMemoryService({
    SharedPreferences? prefs,
    DateTime Function()? clock,
  })  : _prefsOverride = prefs,
        _clock = clock ?? DateTime.now;

  Future<SharedPreferences> _getPrefs() async =>
      _prefsOverride ?? await SharedPreferences.getInstance();

  /// Normalizes a food label into a case- and diacritic-insensitive lookup key.
  static String normalizeKey(String raw) {
    var value = raw.trim().toLowerCase();
    if (value.isEmpty) return '';
    const replacements = <String, String>{
      'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a',
      'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e',
      'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i',
      'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o',
      'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u',
      'ñ': 'n', 'ç': 'c',
    };
    replacements.forEach((src, dst) => value = value.replaceAll(src, dst));
    return value
        .replaceAll(RegExp(r'[^a-z0-9\s]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _sanitizeDisplayName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length <= _maxNameLength) return cleaned;
    return cleaned.substring(0, _maxNameLength).trim();
  }

  static double _roundGrams(double grams) =>
      grams < 10.0 ? double.parse(grams.toStringAsFixed(2)) : double.parse(grams.toStringAsFixed(1));

  /// Loads persisted entries sorted by most recently updated first.
  Future<List<CorrectionMemoryEntry>> getEntries() async {
    try {
      final prefs = await _getPrefs();
      final raw = prefs.getString(storageKey);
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

  /// Records a manual gram adjustment if it is valid and deviates by at least 10%.
  /// Returns `true` if persisted, `false` if ignored.
  Future<bool> recordCorrection(
    String name,
    double originalGrams,
    double correctedGrams,
  ) async {
    if (!originalGrams.isFinite ||
        !correctedGrams.isFinite ||
        originalGrams <= 0 ||
        correctedGrams < minGrams) {
      return false;
    }
    final relativeDelta = (correctedGrams - originalGrams).abs() / originalGrams;
    if (relativeDelta < minRelativeChange) return false;

    final displayName = _sanitizeDisplayName(name);
    final key = normalizeKey(displayName);
    if (displayName.isEmpty || key.isEmpty) return false;

    final current = List<CorrectionMemoryEntry>.from(await getEntries());
    final existingIdx = current.indexWhere((e) => e.normalizedKey == key);
    final nowIso = _clock().toUtc().toIso8601String();

    if (existingIdx >= 0) {
      final existing = current.removeAt(existingIdx);
      final nextCount = existing.count + 1;
      final nextAvg = ((existing.avgGrams * existing.count) + correctedGrams) / nextCount;
      current.add(CorrectionMemoryEntry(
        name: displayName,
        normalizedKey: key,
        avgGrams: _roundGrams(nextAvg),
        count: nextCount,
        updatedAtIso: nowIso,
      ));
    } else {
      current.add(CorrectionMemoryEntry(
        name: displayName,
        normalizedKey: key,
        avgGrams: _roundGrams(correctedGrams),
        count: 1,
        updatedAtIso: nowIso,
      ));
    }

    current.sort((a, b) => b.updatedAtIso.compareTo(a.updatedAtIso));
    final capped = current.length > maxEntries
        ? current.sublist(0, maxEntries)
        : current;

    final prefs = await _getPrefs();
    return prefs.setString(
      storageKey,
      jsonEncode(capped.map((e) => e.toJson()).toList(growable: false)),
    );
  }

  /// Builds a compact 1–[maxItems] line reference block for entries seen at least twice.
  /// Returns an empty string when no eligible entries exist.
  Future<String> buildPromptContext({
    String language = 'es',
    int maxItems = 5,
  }) async {
    if (maxItems <= 0) return '';
    final eligible = (await getEntries())
        .where((e) => e.count >= minCountForPrompt)
        .toList();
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
      final safeName = _sanitizeDisplayName(entry.name);
      if (safeName.isEmpty) continue;
      final grams = entry.avgGrams.round();
      buffer.write(isEn
          ? '\n- $safeName: ~$grams g (adjusted ${entry.count}x)'
          : '\n- $safeName: ~$grams g (ajustado ${entry.count}x)');
    }
    return buffer.toString();
  }

  /// Deletes all saved correction history for privacy/reset.
  Future<void> clear() async {
    final prefs = await _getPrefs();
    await prefs.remove(storageKey);
  }
}
