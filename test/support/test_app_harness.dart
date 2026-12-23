import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps [child] in a deterministic [MaterialApp] with zero theme animation.
Widget wrapTestApp(
  Widget child, {
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode? themeMode,
  Locale? locale,
  bool disableAnimations = false,
  MediaQueryData? mediaQuery,
  bool useScaffold = false,
  bool withLocalizations = true,
}) {
  final home = useScaffold ? Scaffold(body: child) : child;

  return MaterialApp(
    theme: theme,
    darkTheme: darkTheme,
    themeMode: themeMode ?? ThemeMode.system,
    themeAnimationDuration: Duration.zero,
    locale: locale,
    localizationsDelegates:
        withLocalizations ? AppLocalizations.localizationsDelegates : null,
    supportedLocales: withLocalizations
        ? AppLocalizations.supportedLocales
        : const <Locale>[Locale('en', 'US')],
    builder: (mediaQuery != null || disableAnimations)
        ? (context, innerChild) {
            final base = mediaQuery ?? MediaQuery.of(context);
            final effective = disableAnimations
                ? base.copyWith(disableAnimations: true)
                : base;
            return MediaQuery(
              data: effective,
              child: innerChild ?? const SizedBox.shrink(),
            );
          }
        : null,
    home: home,
  );
}

/// Constrains the test viewport to 320px logical width and registers teardown.
void setViewport320(
  WidgetTester tester, {
  double height = 640,
  double devicePixelRatio = 1.0,
}) {
  tester.view.physicalSize = Size(
    320 * devicePixelRatio,
    height * devicePixelRatio,
  );
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
