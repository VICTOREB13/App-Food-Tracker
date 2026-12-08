import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/core/models/model_sanitizer.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'usda_nutrient_parser.dart';

export 'usda_nutrient_parser.dart';

class UsdaFoodItem {
  final int fdcId;
  final String description;
  final String? brandOwner;
  final String? brandName;
  final String? gtinUpc;
  final String? dataType;
  final double? servingSize;
  final String? servingSizeUnit;
  final String? householdServingFullText;
  final String? category;

  // Macronutrients (Kcal, Grams)
  final double calories;
  final double protein;
  final double fat;
  final double carbs;

  // Micronutrients (Fiber in g, Sodium/Calcium/Iron/VitC in mg, VitA in IU/mcg)
  final double fiber;
  final double sodium;
  final double calcium;
  final double iron;
  final double vitaminA;
  final double vitaminC;

  static const Object _sentinel = Object();

  const UsdaFoodItem({
    required this.fdcId,
    required this.description,
    this.brandOwner,
    this.brandName,
    this.gtinUpc,
    this.dataType,
    this.servingSize,
    this.servingSizeUnit,
    this.householdServingFullText,
    this.category,
    required this.calories,
    required this.protein,
    required this.fat,
    required this.carbs,
    this.fiber = 0.0,
    this.sodium = 0.0,
    this.calcium = 0.0,
    this.iron = 0.0,
    this.vitaminA = 0.0,
    this.vitaminC = 0.0,
  });

  UsdaFoodItem copyWith({
    int? fdcId,
    String? description,
    Object? brandOwner = _sentinel,
    Object? brandName = _sentinel,
    Object? gtinUpc = _sentinel,
    Object? dataType = _sentinel,
    Object? servingSize = _sentinel,
    Object? servingSizeUnit = _sentinel,
    Object? householdServingFullText = _sentinel,
    Object? category = _sentinel,
    double? calories,
    double? protein,
    double? fat,
    double? carbs,
    double? fiber,
    double? sodium,
    double? calcium,
    double? iron,
    double? vitaminA,
    double? vitaminC,
  }) {
    return UsdaFoodItem(
      fdcId: fdcId ?? this.fdcId,
      description: description ?? this.description,
      brandOwner: identical(brandOwner, _sentinel) ? this.brandOwner : brandOwner as String?,
      brandName: identical(brandName, _sentinel) ? this.brandName : brandName as String?,
      gtinUpc: identical(gtinUpc, _sentinel) ? this.gtinUpc : gtinUpc as String?,
      dataType: identical(dataType, _sentinel) ? this.dataType : dataType as String?,
      servingSize: identical(servingSize, _sentinel) ? this.servingSize : servingSize as double?,
      servingSizeUnit: identical(servingSizeUnit, _sentinel) ? this.servingSizeUnit : servingSizeUnit as String?,
      householdServingFullText: identical(householdServingFullText, _sentinel)
          ? this.householdServingFullText
          : householdServingFullText as String?,
      category: identical(category, _sentinel) ? this.category : category as String?,
      calories: calories ?? this.calories,
      protein: protein ?? this.protein,
      fat: fat ?? this.fat,
      carbs: carbs ?? this.carbs,
      fiber: fiber ?? this.fiber,
      sodium: sodium ?? this.sodium,
      calcium: calcium ?? this.calcium,
      iron: iron ?? this.iron,
      vitaminA: vitaminA ?? this.vitaminA,
      vitaminC: vitaminC ?? this.vitaminC,
    );
  }

  /// Parses an official FoodData Central JSON response object (supports branded, SR legacy, survey).
  factory UsdaFoodItem.fromFdcJson(Map<String, dynamic> json) {
    final nutrients = json['foodNutrients'];

    final calories = UsdaNutrientParser.parseNutrient(
      nutrients, UsdaNutrientParser.energyIds, targetNumbers: const ['208'],
    );
    final protein = UsdaNutrientParser.parseNutrient(
      nutrients, const [UsdaNutrientParser.idProtein], targetNumbers: const ['203'],
    );
    final fat = UsdaNutrientParser.parseNutrient(
      nutrients, const [UsdaNutrientParser.idFat], targetNumbers: const ['204'],
    );
    final carbs = UsdaNutrientParser.parseNutrient(
      nutrients, const [UsdaNutrientParser.idCarbs], targetNumbers: const ['205'],
    );
    final fiber = UsdaNutrientParser.parseNutrient(
      nutrients, const [UsdaNutrientParser.idFiber], targetNumbers: const ['291'],
    );
    final sodium = UsdaNutrientParser.parseNutrient(
      nutrients, const [UsdaNutrientParser.idSodium], targetNumbers: const ['307'],
    );
    final calcium = UsdaNutrientParser.parseNutrient(
      nutrients, const [UsdaNutrientParser.idCalcium], targetNumbers: const ['301'],
    );
    final iron = UsdaNutrientParser.parseNutrient(
      nutrients, const [UsdaNutrientParser.idIron], targetNumbers: const ['303'],
    );
    final vitaminA = UsdaNutrientParser.parseNutrient(
      nutrients, const [UsdaNutrientParser.idVitaminA, 1106], targetNumbers: const ['318', '320'],
    );
    final vitaminC = UsdaNutrientParser.parseNutrient(
      nutrients, const [UsdaNutrientParser.idVitaminC], targetNumbers: const ['400'],
    );

    return UsdaFoodItem(
      fdcId: (json['fdcId'] as num?)?.toInt() ?? 0,
      description: ModelSanitizer.truncate(
        json['description']?.toString(), ModelSanitizer.maxNameLength, fallback: 'Alimento USDA',
      ),
      brandOwner: ModelSanitizer.truncateNullable(json['brandOwner']?.toString(), ModelSanitizer.maxNameLength),
      brandName: ModelSanitizer.truncateNullable(json['brandName']?.toString(), ModelSanitizer.maxNameLength),
      gtinUpc: ModelSanitizer.truncateNullable(json['gtinUpc']?.toString(), 32),
      dataType: ModelSanitizer.truncateNullable(json['dataType']?.toString(), 64),
      servingSize: (json['servingSize'] as num?)?.toDouble(),
      servingSizeUnit: ModelSanitizer.truncateNullable(json['servingSizeUnit']?.toString(), 32),
      householdServingFullText: ModelSanitizer.truncateNullable(json['householdServingFullText']?.toString(), 128),
      category: ModelSanitizer.truncateNullable(
        json['brandedFoodCategory']?.toString() ?? json['foodCategory']?.toString() ??
            (json['wweiaFoodCategory'] is Map ? json['wweiaFoodCategory']['wweiaFoodCategoryDescription']?.toString() : null),
        100,
      ),
      calories: calories,
      protein: protein,
      fat: fat,
      carbs: carbs,
      fiber: fiber,
      sodium: sodium,
      calcium: calcium,
      iron: iron,
      vitaminA: vitaminA,
      vitaminC: vitaminC,
    );
  }

  /// Converts USDA food item to local PantryItem (for pantry storage or barcode scanning)
  PantryItem toPantryItem({bool isFavorite = false}) {
    return PantryItem(
      name: ModelSanitizer.truncate(description, ModelSanitizer.maxNameLength, fallback: 'Alimento USDA'),
      brand: ModelSanitizer.truncateNullable(brandOwner ?? brandName, ModelSanitizer.maxNameLength),
      category: ModelSanitizer.truncateNullable(category ?? dataType, 100),
      calories: calories,
      protein: protein,
      carbs: carbs,
      fat: fat,
      fiber: fiber,
      sodium: sodium,
      barcode: gtinUpc,
      isFavorite: isFavorite,
    );
  }

  /// Converts USDA food item to FoodItem (for plate/meal logging).
  /// Set [nutrientsPer100g] to true for FDC `/foods/search` payloads whose `foodNutrients` are normalized per 100g.
  FoodItem toFoodItem({
    double? estimatedGrams,
    String? visualJustification,
    bool nutrientsPer100g = false,
  }) {
    final bool isGramUnit =
        servingSizeUnit?.toLowerCase() == 'g' || servingSizeUnit?.toLowerCase() == 'gr';
    final bool hasPositiveGramServing =
        servingSize != null && servingSize! > 0 && isGramUnit;
    final double baseGrams = nutrientsPer100g
        ? 100.0
        : ((servingSize != null && isGramUnit) ? servingSize! : 100.0);
    final double grams = estimatedGrams ??
        (nutrientsPer100g
            ? (hasPositiveGramServing ? servingSize! : 100.0)
            : baseGrams);
    final double ratio = nutrientsPer100g
        ? (grams / 100.0)
        : ((estimatedGrams != null && baseGrams > 0) ? (estimatedGrams / baseGrams) : 1.0);

    return FoodItem(
      name: ModelSanitizer.truncate(description, ModelSanitizer.maxNameLength, fallback: 'Alimento USDA'),
      estimatedGrams: grams,
      calories: ModelSanitizer.clampDouble(calories * ratio),
      protein: ModelSanitizer.clampDouble(protein * ratio),
      carbs: ModelSanitizer.clampDouble(carbs * ratio),
      fat: ModelSanitizer.clampDouble(fat * ratio),
      fiber: ModelSanitizer.clampDouble(fiber * ratio),
      sodium: ModelSanitizer.clampDouble(sodium * ratio, max: 50000.0),
      visualJustification: ModelSanitizer.truncateNullable(
        visualJustification ??
            (householdServingFullText != null
                ? 'Porción USDA: $householdServingFullText ($grams g)'
                : 'Base USDA ($grams g)'),
        ModelSanitizer.maxJustificationLength,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'fdcId': fdcId,
    'description': description,
    'brandOwner': brandOwner,
    'brandName': brandName,
    'gtinUpc': gtinUpc,
    'dataType': dataType,
    'servingSize': servingSize,
    'servingSizeUnit': servingSizeUnit,
    'householdServingFullText': householdServingFullText,
    'category': category,
    'calories': calories,
    'protein': protein,
    'fat': fat,
    'carbs': carbs,
    'fiber': fiber,
    'sodium': sodium,
    'calcium': calcium,
    'iron': iron,
    'vitaminA': vitaminA,
    'vitaminC': vitaminC,
  };

  factory UsdaFoodItem.fromJson(Map<String, dynamic> json) => UsdaFoodItem.fromFdcJson(json);
}
