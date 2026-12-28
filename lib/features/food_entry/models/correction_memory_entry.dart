import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/database/daos/correction_memory_dao.dart';

/// Persisted record summarizing repeated user gram corrections and verified density.
@immutable
class CorrectionMemoryEntry {
  final String name;
  final String normalizedKey;
  final double avgGrams;
  final double m2;
  final int count;
  final double? kcalPer100g;
  final double? proteinPer100g;
  final double? carbsPer100g;
  final double? fatPer100g;
  final double? fiberPer100g;
  final double? sodiumPer100g;
  final double? sugarPer100g;
  final String updatedAtIso;

  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]+');
  static final RegExp _multiSpace = RegExp(r'\s+');
  static const int _maxNameLength = 80;

  const CorrectionMemoryEntry({
    required this.name,
    required this.normalizedKey,
    required this.avgGrams,
    this.m2 = 0.0,
    required this.count,
    this.kcalPer100g,
    this.proteinPer100g,
    this.carbsPer100g,
    this.fatPer100g,
    this.fiberPer100g,
    this.sodiumPer100g,
    this.sugarPer100g,
    required this.updatedAtIso,
  });

  bool get hasVerifiedDensity => kcalPer100g != null && kcalPer100g!.isFinite && kcalPer100g! >= 0;
  double get stdDev => count > 1 ? math.sqrt(math.max(0.0, m2 / (count - 1))) : 0.0;

  static String sanitizeDisplayName(String raw) {
    final cleaned = raw.replaceAll(_controlChars, ' ').replaceAll(_multiSpace, ' ').trim();
    return cleaned.length <= _maxNameLength ? cleaned : cleaned.substring(0, _maxNameLength).trim();
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'normalizedKey': normalizedKey,
        'avgGrams': avgGrams,
        'm2': m2,
        'count': count,
        if (kcalPer100g != null) 'kcalPer100g': kcalPer100g,
        if (proteinPer100g != null) 'proteinPer100g': proteinPer100g,
        if (carbsPer100g != null) 'carbsPer100g': carbsPer100g,
        if (fatPer100g != null) 'fatPer100g': fatPer100g,
        if (fiberPer100g != null) 'fiberPer100g': fiberPer100g,
        if (sodiumPer100g != null) 'sodiumPer100g': sodiumPer100g,
        if (sugarPer100g != null) 'sugarPer100g': sugarPer100g,
        'updatedAtIso': updatedAtIso,
      };

  static CorrectionMemoryEntry fromRecord(FoodCorrectionRecord r) => CorrectionMemoryEntry(
        name: r.displayName,
        normalizedKey: r.normalizedKey,
        avgGrams: r.avgGrams,
        m2: r.m2,
        count: r.count,
        kcalPer100g: r.kcalPer100g,
        proteinPer100g: r.proteinPer100g,
        carbsPer100g: r.carbsPer100g,
        fatPer100g: r.fatPer100g,
        fiberPer100g: r.fiberPer100g,
        sodiumPer100g: r.sodiumPer100g,
        sugarPer100g: r.sugarPer100g,
        updatedAtIso: r.updatedAt,
      );

  static CorrectionMemoryEntry? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final name = sanitizeDisplayName(raw['name']?.toString() ?? '');
    final key = raw['normalizedKey']?.toString().trim() ?? '';
    final avg = _parseNum(raw['avgGrams']);
    final m2 = _parseNum(raw['m2']) ?? 0.0;
    final count = raw['count'] is num ? (raw['count'] as num).toInt() : int.tryParse('${raw['count']}');
    if (name.isEmpty || key.isEmpty || avg == null || avg <= 0 || count == null || count <= 0) {
      return null;
    }
    return CorrectionMemoryEntry(
      name: name,
      normalizedKey: key,
      avgGrams: avg,
      m2: math.max(0.0, m2),
      count: count,
      kcalPer100g: _parseNum(raw['kcalPer100g']),
      proteinPer100g: _parseNum(raw['proteinPer100g']),
      carbsPer100g: _parseNum(raw['carbsPer100g']),
      fatPer100g: _parseNum(raw['fatPer100g']),
      fiberPer100g: _parseNum(raw['fiberPer100g']),
      sodiumPer100g: _parseNum(raw['sodiumPer100g']),
      sugarPer100g: _parseNum(raw['sugarPer100g']),
      updatedAtIso: raw['updatedAtIso']?.toString().trim() ?? '',
    );
  }

  static double? _parseNum(Object? raw) {
    if (raw == null) return null;
    final val = raw is num ? raw.toDouble() : double.tryParse('$raw');
    return (val != null && val.isFinite) ? val : null;
  }
}
