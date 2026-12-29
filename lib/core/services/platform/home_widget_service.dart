import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show Locale;
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:food_tracker/core/services/platform/home_widget_strings.dart';

/// Handler callback for deep links triggered from home widgets.
typedef HomeWidgetDeepLinkHandler = void Function(Uri uri);

/// Service orchestrating data synchronization and interaction with Android Native Home Widgets.
class HomeWidgetService {
  static final HomeWidgetService instance = HomeWidgetService._();
  HomeWidgetService._();

  static const String appGroupId = 'group.com.victorengineer.foodtracker';
  static const String compactWidgetProvider = 'FoodTrackerCompactWidgetProvider';
  static const String wideWidgetProvider = 'FoodTrackerWideWidgetProvider';
  static const String streakWidgetProvider = 'FoodTrackerStreakWidgetProvider';
  static const String actionsWidgetProvider = 'FoodTrackerActionsWidgetProvider';
  static const String fastingWidgetProvider = 'FoodTrackerFastingWidgetProvider';

  HomeWidgetDeepLinkHandler? _deepLinkHandler;
  StreamSubscription<Uri?>? _widgetClickedSubscription;
  bool _isInitialized = false;
  Locale _currentLocale = const Locale('es');
  String? _lastSavedLocaleCode;
  String? _lastSummarySignature;
  String? _lastFastingSignature;
  String? _lastBroadcastSignature;
  bool _pendingBroadcastDirty = false;
  Future<void>? _inFlightLocaleSave;
  String? _inFlightLocaleCode;
  Future<void>? _inFlightUpdateWidgets;
  Future<void>? _inFlightSyncAll;
  String? _inFlightSyncAllCode;

  @visibleForTesting
  static bool? platformSupportedOverride;

  /// Active locale currently utilized for widget string generation.
  Locale get currentLocale => _currentLocale;

  /// Updates active locale in memory.
  void setActiveLocale(Locale locale) {
    _currentLocale = locale;
  }

  /// Whether the host platform supports Android/iOS native home widgets.
  static bool get isPlatformSupported =>
      platformSupportedOverride ?? (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  /// Initializes deep link listeners, app group id, and syncs initial localized strings.
  Future<void> init({HomeWidgetDeepLinkHandler? onDeepLink}) async {
    if (onDeepLink != null) {
      _deepLinkHandler = onDeepLink;
    }

    if (_isInitialized) return;
    _isInitialized = true;

    if (!isPlatformSupported) {
      return;
    }

    try {
      await HomeWidget.setAppGroupId(appGroupId).timeout(const Duration(seconds: 2), onTimeout: () {
        debugPrint('HomeWidget setAppGroupId timeout');
        return null;
      });
    } catch (e) { debugPrint('HomeWidgetService: Failed to set app group id: $e'); }
    try {
      final savedLocale = await HomeWidget.getWidgetData<String>('app_locale_code');
      if (savedLocale != null && savedLocale.isNotEmpty) _currentLocale = Locale(savedLocale);
    } catch (_) {}
    await saveLocaleStrings();
    await updateWidgets();
    try {
      final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget().timeout(const Duration(seconds: 2), onTimeout: () => null);
      if (initialUri != null) handleDeepLink(initialUri);
    } catch (e) { debugPrint('HomeWidgetService: Error checking initial launch uri: $e'); }
    _widgetClickedSubscription?.cancel();
    try {
      _widgetClickedSubscription = HomeWidget.widgetClicked.listen(
        (Uri? uri) { if (uri != null) handleDeepLink(uri); },
        onError: (dynamic error) => debugPrint('HomeWidgetService: Widget clicked listener error: $error'),
      );
    } catch (e) { debugPrint('HomeWidgetService: Failed to subscribe to widget clicked: $e'); }
  }

  /// Sets or updates the active deep link callback.
  void setDeepLinkHandler(HomeWidgetDeepLinkHandler handler) {
    _deepLinkHandler = handler;
  }

  /// Dispatches recognized widget deep links to the registered handler.
  void handleDeepLink(Uri uri) {
    debugPrint('HomeWidgetService: Received deep link: $uri');
    if (uri.scheme == 'foodtracker') {
      _deepLinkHandler?.call(uri);
    }
  }

  /// Persists localized string resources to SharedPreferences for Android widgets.
  /// Coalesces concurrent calls and skips redundant writes when [locale] matches the last synced code.
  Future<void> saveLocaleStrings([Locale? locale, bool force = false]) {
    if (!isPlatformSupported) return Future<void>.value();
    if (locale != null) _currentLocale = locale;
    final localeCode = _currentLocale.languageCode;
    if (!force && _lastSavedLocaleCode == localeCode) return Future<void>.value();
    if (!force && _inFlightLocaleSave != null && _inFlightLocaleCode == localeCode) {
      return _inFlightLocaleSave!;
    }
    final strings = HomeWidgetStrings.fromLocale(_currentLocale);
    late final Future<void> task;
    task = (() async {
      try {
        await Future.wait(strings.toMap().entries.map((e) => HomeWidget.saveWidgetData<String>(e.key, e.value)))
            .timeout(const Duration(seconds: 4));
        _lastSavedLocaleCode = localeCode;
        _pendingBroadcastDirty = true;
      } catch (e) {
        debugPrint('HomeWidgetService: Failed saving widget locale strings: $e');
      } finally {
        if (identical(_inFlightLocaleSave, task)) { _inFlightLocaleSave = null; _inFlightLocaleCode = null; }
      }
    })();
    _inFlightLocaleSave = task; _inFlightLocaleCode = localeCode;
    return task;
  }

  /// Re-syncs all native widgets with active locale strings and updates their UI.
  /// Coalesces concurrent calls and skips duplicate broadcasts when the locale has not changed.
  Future<void> syncAllWidgetsWithLocale(Locale locale, {bool force = false}) {
    final changed = _lastSavedLocaleCode != locale.languageCode;
    setActiveLocale(locale);
    if (!force && !changed) return Future<void>.value();
    if (!force && _inFlightSyncAll != null && _inFlightSyncAllCode == locale.languageCode) {
      return _inFlightSyncAll!;
    }
    late final Future<void> task;
    task = (() async {
      try {
        await saveLocaleStrings(locale, force);
        await updateWidgets(force: force);
      } finally {
        if (identical(_inFlightSyncAll, task)) { _inFlightSyncAll = null; _inFlightSyncAllCode = null; }
      }
    })();
    _inFlightSyncAll = task; _inFlightSyncAllCode = locale.languageCode;
    return task;
  }

  /// Saves macro & calorie summary values into native widget storage.
  Future<void> saveSummaryData({
    required int caloriesConsumed, required int caloriesTarget, required int caloriesLeft,
    required int proteinConsumed, required int proteinLeft,
    required int carbsConsumed, required int carbsLeft,
    required int fatConsumed, required int fatLeft,
    int streakCount = 0,
  }) async {
    if (!isPlatformSupported) return;
    final sig = '$caloriesConsumed|$caloriesTarget|$caloriesLeft|$proteinConsumed|$proteinLeft|$carbsConsumed|$carbsLeft|$fatConsumed|$fatLeft|$streakCount';
    if (_lastSummarySignature == sig) return;
    try {
      await Future.wait([
        HomeWidget.saveWidgetData<int>('calories_consumed', caloriesConsumed),
        HomeWidget.saveWidgetData<int>('calories_target', caloriesTarget),
        HomeWidget.saveWidgetData<int>('calories_left', caloriesLeft),
        HomeWidget.saveWidgetData<int>('protein_consumed', proteinConsumed),
        HomeWidget.saveWidgetData<int>('protein_left', proteinLeft),
        HomeWidget.saveWidgetData<int>('carbs_consumed', carbsConsumed),
        HomeWidget.saveWidgetData<int>('carbs_left', carbsLeft),
        HomeWidget.saveWidgetData<int>('fat_consumed', fatConsumed),
        HomeWidget.saveWidgetData<int>('fat_left', fatLeft),
        HomeWidget.saveWidgetData<int>('streak_count', streakCount),
      ]).timeout(const Duration(seconds: 2));
      _lastSummarySignature = sig;
      _pendingBroadcastDirty = true;
    } catch (e) {
      debugPrint('HomeWidgetService: Failed saving widget data: $e');
    }
  }

  /// Synchronizes fasting state and timing into native widget storage.
  Future<void> updateFastingData({
    required bool isActive, required String timeFormatted, required int targetHours,
  }) async {
    if (!isPlatformSupported) return;
    final sig = '$isActive|$timeFormatted|$targetHours';
    try {
      await saveLocaleStrings();
      if (_lastFastingSignature == sig && !_pendingBroadcastDirty) return;
      await Future.wait([
        HomeWidget.saveWidgetData<bool>('fasting_active', isActive),
        HomeWidget.saveWidgetData<String>('fasting_time_formatted', timeFormatted),
        HomeWidget.saveWidgetData<int>('fasting_target_hours', targetHours),
      ]).timeout(const Duration(seconds: 2));
      _lastFastingSignature = sig;
      await HomeWidget.updateWidget(name: fastingWidgetProvider, androidName: fastingWidgetProvider)
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('HomeWidgetService: Failed updating fasting widget: $e');
    }
  }

  /// Notifies the Android widget subsystem to re-render all Nothing OS widgets.
  /// Coalesces concurrent calls and skips identical consecutive state broadcasts unless [force] is true.
  Future<void> updateWidgets({bool force = false}) {
    if (!isPlatformSupported) return Future<void>.value();
    final sig = '$_lastSavedLocaleCode|$_lastSummarySignature|$_lastFastingSignature';
    if (!force && !_pendingBroadcastDirty && _lastBroadcastSignature == sig) {
      return Future<void>.value();
    }
    if (!force && _inFlightUpdateWidgets != null) return _inFlightUpdateWidgets!;
    final prevSig = _lastBroadcastSignature;
    final wasDirty = _pendingBroadcastDirty;
    _lastBroadcastSignature = sig;
    _pendingBroadcastDirty = false;
    late final Future<void> task;
    task = (() async {
      try {
        await Future.wait([
          HomeWidget.updateWidget(name: compactWidgetProvider, androidName: compactWidgetProvider),
          HomeWidget.updateWidget(name: wideWidgetProvider, androidName: wideWidgetProvider),
          HomeWidget.updateWidget(name: streakWidgetProvider, androidName: streakWidgetProvider),
          HomeWidget.updateWidget(name: actionsWidgetProvider, androidName: actionsWidgetProvider),
          HomeWidget.updateWidget(name: fastingWidgetProvider, androidName: fastingWidgetProvider),
        ]).timeout(const Duration(seconds: 2));
      } catch (e) {
        _lastBroadcastSignature = prevSig;
        _pendingBroadcastDirty = wasDirty || _pendingBroadcastDirty;
        debugPrint('HomeWidgetService: Failed updating native widgets: $e');
      } finally {
        if (identical(_inFlightUpdateWidgets, task)) _inFlightUpdateWidgets = null;
      }
    })();
    _inFlightUpdateWidgets = task;
    return task;
  }

  /// Calculates rounded totals and syncs both data and UI for native widgets.
  Future<void> updateFromDailyTotals({
    required double consumedCalories, required double targetCalories,
    required double consumedProtein, required double targetProtein,
    required double consumedCarbs, required double targetCarbs,
    required double consumedFat, required double targetFat,
    int streakCount = 0,
  }) async {
    await saveLocaleStrings();
    await saveSummaryData(
      caloriesConsumed: consumedCalories.round(), caloriesTarget: targetCalories.round(),
      caloriesLeft: (targetCalories - consumedCalories).round().clamp(0, 99999),
      proteinConsumed: consumedProtein.round(),
      proteinLeft: (targetProtein - consumedProtein).round().clamp(0, 9999),
      carbsConsumed: consumedCarbs.round(),
      carbsLeft: (targetCarbs - consumedCarbs).round().clamp(0, 9999),
      fatConsumed: consumedFat.round(),
      fatLeft: (targetFat - consumedFat).round().clamp(0, 9999),
      streakCount: streakCount,
    );
    await updateWidgets();
  }

  /// Disposes background subscriptions.
  void dispose() {
    _widgetClickedSubscription?.cancel();
    _widgetClickedSubscription = null;
    _deepLinkHandler = null;
    _isInitialized = false;
    _lastSavedLocaleCode = null;
    _lastSummarySignature = null;
    _lastFastingSignature = null;
    _lastBroadcastSignature = null;
    _pendingBroadcastDirty = false;
    _inFlightLocaleSave = null; _inFlightLocaleCode = null;
    _inFlightUpdateWidgets = null; _inFlightSyncAll = null; _inFlightSyncAllCode = null;
  }
}
