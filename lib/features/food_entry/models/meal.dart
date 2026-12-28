import 'package:uuid/uuid.dart';
import 'package:food_tracker/core/models/model_sanitizer.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_breakdown_codec.dart';

class _MealParseCache {
  MealTelemetryData? telemetry;
  List<FoodItem>? items;
}

class Meal {
  final String id;
  final String name;
  final String mealType;
  final DateTime date;
  final String? imagePath;
  final String? imageDhash;
  final List<String> extraImagePaths;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;
  final double fiber;
  final double sodium;
  final double sugar;
  final String? notes;
  final String? aiBreakdownJson;
  final _MealParseCache _cache = _MealParseCache();

  MealTelemetryData get telemetry =>
      _cache.telemetry ??= MealBreakdownCodec.parseTelemetry(aiBreakdownJson);

  MealTelemetryData get _telemetry => telemetry;

  bool get isPartial => _telemetry.isPartial;
  String? get modelUsed => _telemetry.modelUsed;
  bool get isFallback => _telemetry.isFallback;
  String? get thinkingLevel => _telemetry.thinkingLevel;

  List<String> get allImagePaths {
    final primary = imagePath?.trim() ?? '';
    return [
      if (primary.isNotEmpty) primary,
      ...extraImagePaths.where((p) => p.trim().isNotEmpty && p.trim() != primary),
    ];
  }

  String get dateKey {
    final iso = date.toIso8601String();
    return iso.length >= 10 ? iso.substring(0, 10) : iso;
  }

  static const List<String> validMealTypes = ['Desayuno', 'Almuerzo', 'Cena', 'Snack'];
  static const Object _sentinel = Object();

  static List<String> _sanitizeExtraPaths(List<String> raw, String? primaryRaw) {
    final primary = ModelSanitizer.truncateNullable(primaryRaw, ModelSanitizer.maxPathLength);
    final seen = <String>{if (primary != null) primary};
    final out = <String>[];
    for (final entry in raw) {
      final cleaned = ModelSanitizer.truncateNullable(entry, ModelSanitizer.maxPathLength);
      if (cleaned != null && seen.add(cleaned)) out.add(cleaned);
    }
    return List.unmodifiable(out);
  }

  Meal({
    String? id,
    required String name,
    String mealType = 'Almuerzo',
    DateTime? date,
    String? imagePath,
    String? imageDhash,
    List<String> extraImagePaths = const [],
    num? calories,
    num? protein,
    num? carbs,
    num? fat,
    num? fiber,
    num? sodium,
    num? sugar,
    String? notes,
    String? aiBreakdownJson,
    List<FoodItem>? items,
  })  : id = ModelSanitizer.truncate(id, 128, fallback: const Uuid().v4()),
        name = ModelSanitizer.truncate(name, ModelSanitizer.maxNameLength, fallback: 'Comida'),
        mealType = _sanitizeMealType(mealType),
        date = date ?? DateTime.now(),
        imagePath = ModelSanitizer.truncateNullable(imagePath, ModelSanitizer.maxPathLength),
        imageDhash = ModelSanitizer.truncateNullable(imageDhash, 32),
        extraImagePaths = _sanitizeExtraPaths(extraImagePaths, imagePath),
        calories = ModelSanitizer.clampDouble(calories),
        protein = ModelSanitizer.clampDouble(protein),
        carbs = ModelSanitizer.clampDouble(carbs),
        fat = ModelSanitizer.clampDouble(fat),
        fiber = ModelSanitizer.clampDouble(fiber),
        sodium = ModelSanitizer.clampDouble(sodium, max: 50000.0),
        sugar = ModelSanitizer.clampDouble(sugar),
        notes = ModelSanitizer.truncateNullable(notes, ModelSanitizer.maxNotesLength),
        aiBreakdownJson = ModelSanitizer.truncateNullable(
          MealBreakdownCodec.resolveBreakdownJson(
            rawJson: aiBreakdownJson,
            items: items,
            name: name,
            calories: calories,
            protein: protein,
            carbs: carbs,
            fat: fat,
            fiber: fiber,
            sodium: sodium,
            sugar: sugar,
          ),
          ModelSanitizer.maxJsonLength,
        );

  static String _sanitizeMealType(String? raw) {
    if (raw == null) return 'Almuerzo';
    final lower = raw.trim().toLowerCase();
    for (final valid in validMealTypes) {
      if (valid.toLowerCase() == lower) return valid;
    }
    return lower == 'merienda' ? 'Snack' : 'Almuerzo';
  }

  List<FoodItem> get items =>
      _cache.items ??= MealBreakdownCodec.parseItems(aiBreakdownJson);

  int? get confidencePercentage => _telemetry.confidencePercentage;
  int? get calorieErrorMargin => _telemetry.calorieErrorMargin;

  Meal recalculateFromItems(List<FoodItem> newItems) {
    if (newItems.isEmpty) return this;
    double sumCal = 0, sumProt = 0, sumCarbs = 0, sumFat = 0, sumFiber = 0, sumSodium = 0, sumSugar = 0;
    for (final item in newItems) {
      sumCal += item.calories;
      sumProt += item.protein;
      sumCarbs += item.carbs;
      sumFat += item.fat;
      sumFiber += item.fiber;
      sumSodium += item.sodium;
      sumSugar += item.sugar;
    }
    final newBreakdown = MealBreakdownCodec.encodeBreakdown(
      name: name,
      items: newItems,
      calories: sumCal,
      protein: sumProt,
      carbs: sumCarbs,
      fat: sumFat,
      fiber: sumFiber,
      sodium: sumSodium,
      sugar: sumSugar,
      sourceJson: aiBreakdownJson,
    );
    return copyWith(
      calories: sumCal,
      protein: sumProt,
      carbs: sumCarbs,
      fat: sumFat,
      fiber: sumFiber,
      sodium: sumSodium,
      sugar: sumSugar,
      aiBreakdownJson: newBreakdown,
    );
  }

  Meal copyWith({
    String? id,
    String? name,
    String? mealType,
    DateTime? date,
    Object? imagePath = _sentinel,
    Object? imageDhash = _sentinel,
    Object? extraImagePaths = _sentinel,
    double? calories,
    double? protein,
    double? carbs,
    double? fat,
    double? fiber,
    double? sodium,
    double? sugar,
    Object? notes = _sentinel,
    Object? aiBreakdownJson = _sentinel,
  }) {
    return Meal(
      id: id ?? this.id,
      name: name ?? this.name,
      mealType: mealType ?? this.mealType,
      date: date ?? this.date,
      imagePath: identical(imagePath, _sentinel) ? this.imagePath : (imagePath as String?),
      imageDhash: identical(imageDhash, _sentinel) ? this.imageDhash : (imageDhash as String?),
      extraImagePaths: identical(extraImagePaths, _sentinel)
          ? this.extraImagePaths
          : ((extraImagePaths as List<String>?) ?? const []),
      calories: calories ?? this.calories,
      protein: protein ?? this.protein,
      carbs: carbs ?? this.carbs,
      fat: fat ?? this.fat,
      fiber: fiber ?? this.fiber,
      sodium: sodium ?? this.sodium,
      sugar: sugar ?? this.sugar,
      notes: identical(notes, _sentinel) ? this.notes : (notes as String?),
      aiBreakdownJson: identical(aiBreakdownJson, _sentinel)
          ? this.aiBreakdownJson
          : (aiBreakdownJson as String?),
    );
  }

  Map<String, dynamic> toSqliteMap() => {
    'id': id,
    'name': name,
    'meal_type': mealType,
    'date': date.toIso8601String(),
    'date_key': dateKey,
    'image_path': imagePath,
    'image_dhash': imageDhash,
    'calories': calories,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'fiber': fiber,
    'sodium': sodium,
    'sugar': sugar,
    'notes': notes,
    'ai_breakdown_json': aiBreakdownJson,
  };

  factory Meal.fromSqliteMap(Map<String, dynamic> map) => Meal(
    id: map['id']?.toString(),
    name: map['name']?.toString() ?? 'Comida',
    mealType: map['meal_type']?.toString() ?? 'Almuerzo',
    date: ModelSanitizer.parseDate(map['date']),
    imagePath: map['image_path']?.toString(),
    imageDhash: map['image_dhash']?.toString(),
    calories: ModelSanitizer.clampDouble(map['calories']),
    protein: ModelSanitizer.clampDouble(map['protein']),
    carbs: ModelSanitizer.clampDouble(map['carbs']),
    fat: ModelSanitizer.clampDouble(map['fat']),
    fiber: ModelSanitizer.clampDouble(map['fiber']),
    sodium: ModelSanitizer.clampDouble(map['sodium'], max: 50000.0),
    sugar: ModelSanitizer.clampDouble(map['sugar']),
    notes: map['notes']?.toString(),
    aiBreakdownJson: map['ai_breakdown_json']?.toString(),
  );

  Map<String, dynamic> toMap() => toSqliteMap();
  factory Meal.fromMap(Map<String, dynamic> map) => Meal.fromSqliteMap(map);
  Map<String, dynamic> toJson() => toSqliteMap();
  factory Meal.fromJson(Map<String, dynamic> json) => Meal.fromSqliteMap(json);
}
