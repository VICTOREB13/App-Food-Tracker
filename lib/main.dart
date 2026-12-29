import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'features/settings_profile/settings_profile.dart';
import 'core/di/service_locator.dart';
import 'l10n/app_localizations.dart';
import 'features/dashboard/dashboard.dart';

import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/services/platform/notification_service.dart';

void main() {
  if (kDebugMode) {
    MarionetteBinding.ensureInitialized();
  } else {
    WidgetsFlutterBinding.ensureInitialized();
  }

  // Register SIL OFL-1.1 license for the bundled Allo font family.
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('lib/assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(<String>['Allo'], license);
  });

  // Intercept uncaught framework and asynchronous errors to prevent native black screen crashes
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exception}');
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('PlatformDispatcher uncaught error: $error\n$stack');
    return true; // Mark as handled to keep app running
  };

  // Synchronously configure service locator for dependency injection
  setupServiceLocator();

  // Render UI immediately at frame 0 to prevent Android 16 ANR/Watchdog kills
  runApp(const NutriTrackerApp());

  // Initialize heavy background services asynchronously without blocking initial frame
  unawaited(_initializeBackgroundServices());
}

Future<void> _initializeBackgroundServices() async {
  await Future.wait([
    _runSafe('Theme load', () => ThemeManager.instance.loadTheme().timeout(
          const Duration(seconds: 2),
          onTimeout: () => debugPrint('Theme load timeout warning'),
        )),
    _runSafe('Locale load', () => SettingsProfileController.instance.loadLocale().timeout(
          const Duration(seconds: 2),
          onTimeout: () => debugPrint('Locale load timeout warning'),
        )),
    _runSafe(
      'DateFormatting initialization',
      () => Future.wait(
        AppLocalizations.supportedLocales
            .map((locale) => initializeDateFormatting(locale.languageCode, null)),
      ),
    ),
  ]);

  await Future.wait([
    _runSafe('Database initialization', () async {
      await DatabaseService.instance.init().timeout(
        const Duration(seconds: 4),
        onTimeout: () => debugPrint('DatabaseService init timeout warning'),
      );
      await AnalysisQueueService.instance.init().timeout(
        const Duration(seconds: 3),
        onTimeout: () => debugPrint('AnalysisQueueService init timeout warning'),
      );
    }),
    _runSafe('NotificationService initialization', () => NotificationService.instance.init().timeout(
          const Duration(seconds: 2),
          onTimeout: () => debugPrint('NotificationService init timeout warning'),
        )),
  ]);
}

Future<void> _runSafe(String label, Future<void> Function() action) async {
  try {
    await action();
  } catch (e, stack) {
    debugPrint('$label warning: $e\n$stack');
  }
}

class NutriTrackerApp extends StatefulWidget {
  final bool? hasCompletedOnboarding;
  final Locale? locale;

  const NutriTrackerApp({
    super.key,
    this.hasCompletedOnboarding,
    this.locale,
  });

  @override
  State<NutriTrackerApp> createState() => _NutriTrackerAppState();
}

class _NutriTrackerAppState extends State<NutriTrackerApp> with WidgetsBindingObserver {
  late bool _hasCompletedOnboarding;
  late ThemeMode _themeMode;
  late Locale? _ctrlLocale;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _themeMode = ThemeManager.instance.themeMode;
    _ctrlLocale = SettingsProfileController.instance.currentLocale;
    ThemeManager.instance.addListener(_onThemeChanged);
    SettingsProfileController.instance.addListener(_onSettingsChanged);
    _hasCompletedOnboarding = widget.hasCompletedOnboarding ?? true;
    if (widget.hasCompletedOnboarding == null) {
      _checkOnboardingInBackground();
    }
  }

  @override
  void dispose() {
    ThemeManager.instance.removeListener(_onThemeChanged);
    SettingsProfileController.instance.removeListener(_onSettingsChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onThemeChanged() {
    final next = ThemeManager.instance.themeMode;
    if (mounted && next != _themeMode) {
      setState(() => _themeMode = next);
    }
  }

  void _onSettingsChanged() {
    final next = SettingsProfileController.instance.currentLocale;
    if (mounted && next != _ctrlLocale) {
      setState(() => _ctrlLocale = next);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(AnalysisQueueService.instance.onAppResumed());
    }
  }

  @override
  void didUpdateWidget(covariant NutriTrackerApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasCompletedOnboarding != null &&
        widget.hasCompletedOnboarding != oldWidget.hasCompletedOnboarding) {
      _hasCompletedOnboarding = widget.hasCompletedOnboarding!;
    }
  }

  Future<void> _checkOnboardingInBackground() async {
    try {
      final completed = await SecureStorageService.instance
          .hasCompletedOnboarding()
          .timeout(
            const Duration(seconds: 2),
            onTimeout: () => true,
          );
      if (!completed) {
        // Fallback verification against local SQLite profile
        // If the user already has a persisted profile, avoid booting them into onboarding
        // due to transient Keystore delay or timeout.
        final profile = await DatabaseService.instance.getUserProfile().timeout(
          const Duration(seconds: 1),
          onTimeout: () => null,
        );
        if (profile != null) {
          unawaited(SecureStorageService.instance.setCompletedOnboarding(true));
          return;
        }
      }
      if (mounted && _hasCompletedOnboarding != completed) {
        setState(() => _hasCompletedOnboarding = completed);
      }
    } catch (e) {
      debugPrint('Onboarding background check warning: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetLocale = widget.locale ?? _ctrlLocale;
    Locale? effectiveLocale;
    if (targetLocale != null) {
      final isSupported = AppLocalizations.supportedLocales.any(
        (s) => s.languageCode == targetLocale.languageCode,
      );
      effectiveLocale = isSupported ? targetLocale : const Locale('es');
    }

    return MaterialApp(
      title: 'Victor Engineer - Food Tracker',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: effectiveLocale,
      localeResolutionCallback: (deviceLocale, supportedLocales) {
        if (effectiveLocale != null) return effectiveLocale;
        if (deviceLocale != null) {
          for (final supported in supportedLocales) {
            if (supported.languageCode == deviceLocale.languageCode) {
              return supported;
            }
          }
        }
        return const Locale('es');
      },
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: _hasCompletedOnboarding
            ? const AppShellView(key: ValueKey('dashboard'))
            : OnboardingView(
                key: const ValueKey('onboarding'),
                onCompleted: () {
                  if (mounted) {
                    setState(() => _hasCompletedOnboarding = true);
                  }
                },
              ),
      ),
    );
  }
}
