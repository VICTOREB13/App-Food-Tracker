import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/features/settings_profile/widgets/onboarding/biometric_wheel_picker.dart';
import 'package:food_tracker/features/settings_profile/widgets/onboarding/onboarding_activity_step.dart';
import 'package:food_tracker/features/settings_profile/widgets/onboarding/onboarding_biometrics_step.dart';
import 'package:food_tracker/features/settings_profile/widgets/onboarding/onboarding_bottom_nav.dart';
import 'package:food_tracker/features/settings_profile/widgets/onboarding/onboarding_goal_step.dart';
import 'package:food_tracker/features/settings_profile/widgets/onboarding/onboarding_permissions_step.dart';
import 'package:food_tracker/features/settings_profile/widgets/onboarding/onboarding_stories_bar.dart';
import 'package:food_tracker/features/settings_profile/widgets/onboarding/onboarding_trust_seals.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void main() {
  Widget wrapApp({
    required Widget child,
    required ThemeData theme,
    Locale locale = const Locale('es'),
    bool disableAnimations = false,
  }) {
    return MaterialApp(
      theme: theme,
      themeAnimationDuration: Duration.zero,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(body: child),
      ),
    );
  }

  UserProfile buildSampleProfile() {
    return UserProfile(
      name: 'Victor',
      age: 28,
      gender: 'male',
      height: 175,
      weight: 75,
      activityLevel: 'moderate',
      bodyGoal: 'fat_loss',
      estimatedSteps: 10000,
      bmr: 1720,
      tdee: 2666,
      targetCalories: 2166,
      targetProtein: 150,
      targetCarbs: 240,
      targetFat: 60,
    );
  }

  void setNarrowViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('Issue #9 Onboarding Widgets', () {
    testWidgets('OnboardingStoriesBar renders segments and respects disableAnimations', (tester) async {
      await tester.pumpWidget(
        wrapApp(
          theme: AppTheme.lightTheme,
          disableAnimations: true,
          child: const Center(
            child: OnboardingStoriesBar(currentStep: 1, totalSteps: 4),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boxes = tester.widgetList<AnimatedFractionallySizedBox>(
        find.byType(AnimatedFractionallySizedBox),
      ).toList();
      expect(boxes.length, equals(4));
      expect(boxes[0].widthFactor, equals(1.0));
      expect(boxes[1].widthFactor, equals(1.0));
      expect(boxes[2].widthFactor, equals(0.0));
      expect(boxes[3].widthFactor, equals(0.0));
      expect(boxes[0].duration, equals(Duration.zero));
      expect(find.bySemanticsLabel('Paso 2 de 4'), findsOneWidget);

      await tester.pumpWidget(
        wrapApp(
          theme: AppTheme.darkTheme,
          locale: const Locale('en'),
          disableAnimations: false,
          child: const Center(
            child: OnboardingStoriesBar(currentStep: 3, totalSteps: 4),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Step 4 of 4'), findsOneWidget);
      final animated = tester.widgetList<AnimatedFractionallySizedBox>(
        find.byType(AnimatedFractionallySizedBox),
      ).first;
      expect(animated.duration, equals(const Duration(milliseconds: 220)));
    });

    testWidgets('OnboardingTrustSeals renders in light and dark at 320dp without overflow', (tester) async {
      setNarrowViewport(tester);
      for (final isDark in [false, true]) {
        await tester.pumpWidget(
          wrapApp(
            theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
            locale: isDark ? const Locale('en') : const Locale('es'),
            child: const Center(child: OnboardingTrustSeals()),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.offline_bolt_outlined), findsOneWidget);
        expect(find.byIcon(Icons.key_outlined), findsOneWidget);
        expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      }
    });

    testWidgets('OnboardingPermissionsStep toggles camera/mic/notifications and uses AI lavender note', (tester) async {
      setNarrowViewport(tester);
      var cam = false;
      var mic = false;
      var notif = false;

      await tester.pumpWidget(
        wrapApp(
          theme: AppTheme.lightTheme,
          child: StatefulBuilder(
            builder: (ctx, setState) => SingleChildScrollView(
              child: OnboardingPermissionsStep(
                cameraEnabled: cam,
                microphoneEnabled: mic,
                notificationsEnabled: notif,
                onCameraChanged: (v) => setState(() => cam = v),
                onMicrophoneChanged: (v) => setState(() => mic = v),
                onNotificationsChanged: (v) => setState(() => notif = v),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Permisos opcionales'), findsOneWidget);
      expect(find.text('Luego'), findsNWidgets(3));

      await tester.tap(find.text('Cámara'));
      await tester.pumpAndSettle();
      expect(cam, isTrue);
      expect(find.text('Previsto'), findsOneWidget);

      await tester.tap(find.text('Micrófono'));
      await tester.tap(find.text('Notificaciones'));
      await tester.pumpAndSettle();
      expect(mic, isTrue);
      expect(notif, isTrue);
      expect(find.text('Previsto'), findsNWidgets(3));
    });

    testWidgets('BiometricWheelPicker sheet opens, confirms selected value, and disposes cleanly', (tester) async {
      setNarrowViewport(tester);
      double? pickedValue;

      await tester.pumpWidget(
        wrapApp(
          theme: AppTheme.darkTheme,
          child: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  pickedValue = await BiometricWheelPicker.show(
                    ctx,
                    title: 'Elegir edad',
                    unit: 'años',
                    minValue: 10,
                    maxValue: 120,
                    initialValue: 28,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Elegir edad'), findsOneWidget);
      expect(find.text('28 años'), findsOneWidget);

      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(pickedValue, equals(28.0));
      expect(find.text('Elegir edad'), findsNothing);
    });

    testWidgets('OnboardingBiometricsStep keeps 3 TextFields and opens wheel picker button', (tester) async {
      setNarrowViewport(tester);
      int currentAge = 28;
      double currentHeight = 175;
      double currentWeight = 75;

      await tester.pumpWidget(
        wrapApp(
          theme: AppTheme.lightTheme,
          child: OnboardingBiometricsStep(
            gender: 'male',
            age: currentAge,
            height: currentHeight,
            weight: currentWeight,
            onChanged: ({gender, age, height, weight}) {
              if (age != null) currentAge = age;
              if (height != null) currentHeight = height;
              if (weight != null) currentWeight = weight;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsNWidgets(3));
      expect(find.byIcon(Icons.unfold_more_rounded), findsNWidgets(3));

      await tester.tap(find.byIcon(Icons.unfold_more_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('Elegir edad'), findsOneWidget);
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(currentAge, equals(28));
    });

    testWidgets('ActivityStep, GoalStep, and BottomNav render at 320dp in light and dark with zero overflow', (tester) async {
      setNarrowViewport(tester);
      final profile = buildSampleProfile();

      for (final isDark in [false, true]) {
        final theme = isDark ? AppTheme.darkTheme : AppTheme.lightTheme;
        final locale = isDark ? const Locale('en') : const Locale('es');

        await tester.pumpWidget(
          wrapApp(
            theme: theme,
            locale: locale,
            child: OnboardingActivityStep(
              activityLevel: 'very_active',
              estimatedSteps: 12000,
              onChanged: ({activityLevel, estimatedSteps}) {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining(isDark ? '12,000' : '12.000'), findsWidgets);

        await tester.pumpWidget(
          wrapApp(
            theme: theme,
            locale: locale,
            child: OnboardingGoalStep(
              bodyGoal: 'maintenance',
              profile: profile,
              onGoalChanged: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('2166'), findsOneWidget);

        await tester.pumpWidget(
          wrapApp(
            theme: theme,
            locale: locale,
            child: OnboardingBottomNav(
              currentStep: 1,
              isSaving: false,
              isValid: false,
              onPrev: () {},
              onNext: () {},
              onFinish: () {},
              onInvalidTap: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final continueBtn = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
        final bg = continueBtn.style?.backgroundColor?.resolve({});
        final fg = continueBtn.style?.foregroundColor?.resolve({});
        expect(bg, equals(isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5)));
        expect(fg, equals(isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B)));
      }
    });
  });
}
