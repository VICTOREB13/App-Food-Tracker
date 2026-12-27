import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.controller.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.view.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/clinical_export_dialog.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/quick_weight_entry_dialog.dart';
import 'package:food_tracker/features/dashboard/app_shell.view.dart';
import 'package:food_tracker/features/dashboard/widgets/daily_calorie_summary_card.dart';
import 'package:food_tracker/features/data_backup/data_backup.view.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/features/settings_profile/onboarding.view.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/activity_goal_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/biometric_inputs_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/master_prompt_bottom_sheet.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/metabolic_summary_bento_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../../../support/fake_secure_storage.dart';

class _EmptyWeightDao extends Fake implements IWeightLogDao {
  @override Future<List<WeightLog>> getWeightLogsLastDays(int days) async => const [];
  @override Future<List<WeightLog>> getAllWeightLogs() async => const [];
  @override Future<WeightLog?> getLatestWeightLog() async => null;
}

class _EmptyProfileDao extends Fake implements IUserProfileDao {
  @override Future<UserProfile?> getUserProfile() async => null;
}

UserProfile _sampleProfile({String gender = 'female'}) => UserProfile(
  name: 'Ana',
  age: 30,
  gender: gender,
  height: 165,
  weight: 60,
  activityLevel: 'moderate',
  bodyGoal: 'fat_loss',
  bmr: 1320.3,
  tdee: 2046.5,
  targetCalories: 1546.5,
  targetProtein: 120,
  targetCarbs: 150,
  targetFat: 48,
);

Widget _wrap320(Widget child, {required ThemeData theme}) => MaterialApp(
  theme: theme,
  themeAnimationDuration: Duration.zero,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('es'),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('UI hardening: focus, onboarding nav, and 320dp layout', () {
    testWidgets('BiometricInputsCard attaches FocusNode, preserves focus, and clears unfocused null name', (tester) async {
      await tester.pumpWidget(_wrap320(
        BiometricInputsCard(
          initialName: 'Ana', initialAge: 30, initialGender: 'female',
          initialHeight: 165, initialWeight: 60,
          onChanged: ({name, age, gender, height, weight}) {},
        ),
        theme: AppTheme.lightTheme,
      ));
      await tester.pump();

      final nameField = tester.widget<TextField>(find.byType(TextField).first);
      expect(nameField.focusNode, isNotNull);
      nameField.focusNode!.requestFocus();
      await tester.pump();

      await tester.pumpWidget(_wrap320(
        BiometricInputsCard(
          initialName: 'Other', initialAge: 30, initialGender: 'female',
          initialHeight: 165, initialWeight: 60,
          onChanged: ({name, age, gender, height, weight}) {},
        ),
        theme: AppTheme.lightTheme,
      ));
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, equals('Ana'));

      nameField.focusNode!.unfocus();
      await tester.pump();
      await tester.pumpWidget(_wrap320(
        BiometricInputsCard(
          initialName: null, initialAge: 30, initialGender: 'female',
          initialHeight: 165, initialWeight: 60,
          onChanged: ({name, age, gender, height, weight}) {},
        ),
        theme: AppTheme.lightTheme,
      ));
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, equals(''));
    });

    testWidgets('OnboardingView navigates to AppShellView when completed', (tester) async {
      final fakeStore = FakeSecureStorage();
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(fakeStore));
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, _) async {
            await d.execute('CREATE TABLE user_profile (id TEXT PRIMARY KEY, name TEXT, age INTEGER NOT NULL, gender TEXT NOT NULL, height REAL NOT NULL, weight REAL NOT NULL, activity_level TEXT NOT NULL, body_goal TEXT NOT NULL, estimated_steps INTEGER NOT NULL DEFAULT 8000, bmr REAL NOT NULL, tdee REAL NOT NULL, target_calories REAL NOT NULL, target_protein REAL NOT NULL, target_carbs REAL NOT NULL, target_fat REAL NOT NULL, master_prompt TEXT, updated_at TEXT NOT NULL)');
            await d.execute('CREATE TABLE meals (id TEXT PRIMARY KEY, name TEXT NOT NULL, meal_type TEXT NOT NULL, date TEXT NOT NULL, image_path TEXT, calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL, fat REAL NOT NULL, notes TEXT, ai_breakdown_json TEXT)');
          },
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(db);
      addTearDown(() async {
        await DatabaseService.instance.closeForTesting();
        SecureStorageService.resetInstance();
        SettingsProfileController.resetInstance();
      });

      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(
        locale: Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: OnboardingView(),
      ));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Ana');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '30');
      await tester.enterText(fields.at(1), '165');
      await tester.enterText(fields.at(2), '60');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar y Comenzar'));
      await tester.pumpAndSettle();

      expect(find.byType(AppShellView), findsOneWidget);
    });

    testWidgets('Hardened cards and dialogs render at 320dp in light and dark without overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final profile = _sampleProfile(gender: 'mujer');
      final wCtrl = BiometricsWeightController(
        weightLogDao: _EmptyWeightDao(),
        userProfileDao: _EmptyProfileDao(),
      );

      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final widgets = <Widget>[
          BiometricInputsCard(
            initialName: 'Ana', initialAge: 30, initialGender: 'female',
            initialHeight: 165, initialWeight: 60,
            onChanged: ({name, age, gender, height, weight}) {},
          ),
          ActivityGoalSelectorCard(
            initialActivityLevel: 'moderate', initialBodyGoal: 'fat_loss',
            initialEstimatedSteps: 8000,
            onChanged: ({activityLevel, bodyGoal, estimatedSteps}) {},
          ),
          MetabolicSummaryBentoCard(profile: profile),
          BiometricsWeightView(controller: wCtrl),
          const DailyCalorieSummaryCard(
            currentCalories: 1500, currentProtein: 110, currentCarbs: 150, currentFat: 50,
            goals: DailyGoals(calories: 2000, protein: 140, carbs: 220, fat: 65),
          ),
          const DataBackupView(),
          const QuickWeightEntryDialog(initialWeight: 70),
        ];
        for (final w in widgets) {
          await tester.pumpWidget(_wrap320(w, theme: theme));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '${w.runtimeType} (${theme.brightness})');
        }

        await tester.pumpWidget(_wrap320(
          SizedBox(height: 500, child: MasterPromptBottomSheet(profile: profile, onSaved: (_) {})),
          theme: theme,
        ));
        await tester.pump();
        expect(find.textContaining('Femenino'), findsOneWidget);
        expect(find.textContaining('Masculino'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(_wrap320(
          Builder(builder: (ctx) => ElevatedButton(
            onPressed: () => showClinicalExportDialog(ctx),
            child: const Text('Export'),
          )),
          theme: theme,
        ));
        await tester.tap(find.text('Export'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });
}
