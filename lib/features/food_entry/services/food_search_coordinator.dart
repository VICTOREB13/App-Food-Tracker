import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/models/nutritional_recommendation.dart';
import 'package:food_tracker/core/models/usda_food_item.dart';
import 'package:food_tracker/core/services/nutrition/open_food_facts_service.dart';
import 'package:food_tracker/core/services/nutrition/usda_food_data_service.dart';
import 'package:food_tracker/core/services/platform/background_analysis_service.dart';
import 'package:food_tracker/core/utils/text_normalizer.dart';
import 'package:food_tracker/features/dashboard/services/recommendations/recommendation_dish_catalog.dart';
import 'package:food_tracker/features/food_entry/models/food_search_suggestion.dart';
import 'package:food_tracker/features/food_entry/models/meal_template.dart';
import 'package:food_tracker/features/food_entry/services/offline_food_estimator_service.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

class _SearchCacheEntry {
  final List<FoodSearchSuggestion> results;
  final DateTime expiresAt;
  const _SearchCacheEntry(this.results, this.expiresAt);
}

/// Parallel local-first food search coordinator with caching, offline short-circuit,
/// and stale-response sequence guarding.
class FoodSearchCoordinator {
  static const int maxCacheEntries = 50;
  static const Duration cacheTtl = Duration(minutes: 10);

  static FoodSearchCoordinator _instance = FoodSearchCoordinator._();
  static FoodSearchCoordinator get instance => _instance;

  final Future<List<PantryItem>> Function(String query) _pantryLoader;
  final Future<List<MealTemplate>> Function() _templateLoader;
  final List<RecommendedDish> Function() _dishCatalogLoader;
  final List<FoodSearchSuggestion> Function(String query) _embeddedCatalogLoader;
  final Future<List<PantryItem>> Function(String query) _offLoader;
  final Future<List<UsdaFoodItem>> Function(String query) _usdaLoader;
  final Future<bool> Function() _isOnline;
  final DateTime Function() _clock;

  final LinkedHashMap<String, _SearchCacheEntry> _cache = LinkedHashMap<String, _SearchCacheEntry>();
  int _latestSeq = 0;

  FoodSearchCoordinator._({
    Future<List<PantryItem>> Function(String query)? pantryLoader,
    Future<List<MealTemplate>> Function()? templateLoader,
    List<RecommendedDish> Function()? dishCatalogLoader,
    List<FoodSearchSuggestion> Function(String query)? embeddedCatalogLoader,
    Future<List<PantryItem>> Function(String query)? offLoader,
    Future<List<UsdaFoodItem>> Function(String query)? usdaLoader,
    Future<bool> Function()? isOnline,
    DateTime Function()? clock,
  })  : _pantryLoader = pantryLoader ?? ((q) => resolveService<DatabaseService>(() => DatabaseService.instance).getPantryItems(query: q)),
        _templateLoader = templateLoader ?? (() => resolveService<DatabaseService>(() => DatabaseService.instance).mealTemplateDao.getAllTemplates()),
        _dishCatalogLoader = dishCatalogLoader ?? (() => RecommendationDishCatalog.dishes),
        _embeddedCatalogLoader = embeddedCatalogLoader ?? _defaultEmbeddedCatalog,
        _offLoader = offLoader ?? ((q) => resolveService<OpenFoodFactsService>(() => OpenFoodFactsService.instance).searchProductsByText(q, pageSize: 4)),
        _usdaLoader = usdaLoader ?? ((q) => resolveService<UsdaFoodDataService>(() => UsdaFoodDataService.instance).searchFoods(q, pageSize: 3)),
        _isOnline = isOnline ?? (() => resolveService<BackgroundAnalysisService>(() => BackgroundAnalysisService.instance).isOnline()),
        _clock = clock ?? DateTime.now;

  @visibleForTesting
  factory FoodSearchCoordinator.custom({
    Future<List<PantryItem>> Function(String query)? pantryLoader,
    Future<List<MealTemplate>> Function()? templateLoader,
    List<RecommendedDish> Function()? dishCatalogLoader,
    List<FoodSearchSuggestion> Function(String query)? embeddedCatalogLoader,
    Future<List<PantryItem>> Function(String query)? offLoader,
    Future<List<UsdaFoodItem>> Function(String query)? usdaLoader,
    Future<bool> Function()? isOnline,
    DateTime Function()? clock,
  }) =>
      FoodSearchCoordinator._(
        pantryLoader: pantryLoader,
        templateLoader: templateLoader,
        dishCatalogLoader: dishCatalogLoader,
        embeddedCatalogLoader: embeddedCatalogLoader,
        offLoader: offLoader,
        usdaLoader: usdaLoader,
        isOnline: isOnline,
        clock: clock,
      );

  @visibleForTesting
  static void setMockInstance(FoodSearchCoordinator mock) => _instance = mock;

  @visibleForTesting
  static void resetInstance() => _instance = FoodSearchCoordinator._();

  static List<FoodSearchSuggestion> _defaultEmbeddedCatalog(String query) =>
      resolveService<OfflineFoodEstimatorService>(() => OfflineFoodEstimatorService.instance)
          .searchCatalog(query: query, limit: 3)
          .map(
            (m) => FoodSearchSuggestion(
              name: m.name,
              caloriesPer100g: m.calories,
              proteinPer100g: m.protein,
              carbsPer100g: m.carbs,
              fatPer100g: m.fat,
              fiberPer100g: m.fiber,
              sodiumPer100g: m.sodium,
              sugarPer100g: m.sugar,
              source: FoodSourceBadge.local,
            ),
          )
          .toList(growable: false);

  /// Clears in-memory search cache and resets sequence guard.
  void clearCache() => _cache.clear();

  /// Executes local-first search followed by parallel remote queries when online.
  /// Returns an empty list if superseded by a newer search invocation.
  Future<List<FoodSearchSuggestion>> search(String query) async {
    final clean = query.trim();
    if (clean.length < 2) return const [];

    final seq = ++_latestSeq;
    final normQuery = TextNormalizer.normalize(clean);
    final cached = _readCache(normQuery);
    if (cached != null) return cached;

    final results = <FoodSearchSuggestion>[];
    final seenKeys = <String>{};

    void addUnique(FoodSearchSuggestion s) {
      final key = '${s.source.name}|${TextNormalizer.normalize(s.name)}|${TextNormalizer.normalize(s.brand ?? '')}';
      if (seenKeys.add(key)) results.add(s);
    }

    // Phase 1: Local-first (pantry + meal templates + embedded catalog + recommendation dishes).
    try {
      final pantry = await _pantryLoader(clean);
      for (final p in pantry.take(4)) {
        final factor = p.servingSize > 0 ? 100.0 / p.servingSize : 1.0;
        addUnique(FoodSearchSuggestion(
          name: p.name,
          brand: p.brand,
          caloriesPer100g: p.calories * factor,
          proteinPer100g: p.protein * factor,
          carbsPer100g: p.carbs * factor,
          fatPer100g: p.fat * factor,
          fiberPer100g: p.fiber * factor,
          sodiumPer100g: p.sodium * factor,
          sugarPer100g: p.sugar * factor,
          source: FoodSourceBadge.local,
        ));
      }
    } catch (_) {}

    try {
      final templates = await _templateLoader();
      for (final t in templates) {
        if (!TextNormalizer.normalize(t.name).contains(normQuery)) continue;
        addUnique(FoodSearchSuggestion(
          name: t.name,
          caloriesPer100g: t.calories,
          proteinPer100g: t.protein,
          carbsPer100g: t.carbs,
          fatPer100g: t.fat,
          fiberPer100g: t.fiber,
          sodiumPer100g: t.sodium,
          sugarPer100g: t.sugar,
          source: FoodSourceBadge.local,
        ));
        if (results.length >= 6) break;
      }
    } catch (_) {}

    for (final m in _embeddedCatalogLoader(clean)) {
      addUnique(m);
    }

    for (final dish in _dishCatalogLoader()) {
      final dishHaystack = TextNormalizer.normalize('${dish.name} ${dish.ingredients.join(' ')}');
      if (!dishHaystack.contains(normQuery)) continue;
      addUnique(FoodSearchSuggestion(
        name: dish.name,
        caloriesPer100g: dish.calories,
        proteinPer100g: dish.protein,
        carbsPer100g: dish.carbs,
        fatPer100g: dish.fat,
        source: FoodSourceBadge.local,
      ));
      if (results.length >= 10) break;
    }

    if (seq != _latestSeq) return const [];

    // Phase 2: Offline short-circuit before network calls.
    bool online = true;
    try {
      online = await _isOnline();
    } catch (_) {
      online = true;
    }

    if (seq != _latestSeq) return const [];

    if (online) {
      final remoteBatches = await Future.wait<List<FoodSearchSuggestion>>([
        _fetchOffSuggestions(clean),
        _fetchUsdaSuggestions(clean),
      ]);
      if (seq != _latestSeq) return const [];
      for (final batch in remoteBatches) {
        for (final item in batch) {
          addUnique(item);
        }
      }
    }

    final snapshot = List<FoodSearchSuggestion>.unmodifiable(results);
    if (online) {
      _writeCache(normQuery, snapshot);
    }
    return snapshot;
  }

  Future<List<FoodSearchSuggestion>> _fetchOffSuggestions(String query) async {
    try {
      final offMatches = await _offLoader(query).timeout(const Duration(seconds: 4));
      return offMatches
          .map(
            (p) => FoodSearchSuggestion(
              name: p.name,
              brand: p.brand,
              caloriesPer100g: p.calories,
              proteinPer100g: p.protein,
              carbsPer100g: p.carbs,
              fatPer100g: p.fat,
              fiberPer100g: p.fiber,
              sodiumPer100g: p.sodium,
              sugarPer100g: p.sugar,
              source: FoodSourceBadge.openFoodFacts,
            ),
          )
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<List<FoodSearchSuggestion>> _fetchUsdaSuggestions(String query) async {
    try {
      final usdaMatches = await _usdaLoader(query).timeout(const Duration(seconds: 4));
      return usdaMatches
          .map(
            (u) => FoodSearchSuggestion(
              name: u.description,
              brand: u.brandName ?? u.brandOwner,
              caloriesPer100g: u.calories,
              proteinPer100g: u.protein,
              carbsPer100g: u.carbs,
              fatPer100g: u.fat,
              fiberPer100g: u.fiber,
              sodiumPer100g: u.sodium,
              source: FoodSourceBadge.usda,
            ),
          )
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  List<FoodSearchSuggestion>? _readCache(String key) {
    final entry = _cache[key];
    if (entry == null) return null;
    if (!_clock().isBefore(entry.expiresAt)) {
      _cache.remove(key);
      return null;
    }
    _cache.remove(key);
    _cache[key] = entry;
    return entry.results;
  }

  void _writeCache(String key, List<FoodSearchSuggestion> results) {
    _cache.remove(key);
    _cache[key] = _SearchCacheEntry(results, _clock().add(cacheTtl));
    while (_cache.length > maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }
}
