import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/interfaces/diet_advisor_service_interface.dart';
import 'package:food_tracker/core/models/diet_pattern_insight.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/clinical_export_dialog.dart';
import 'package:food_tracker/features/dashboard/widgets/recommendations/ai_diet_pattern_sheet.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/features/settings_profile/widgets/profile/master_prompt_bottom_sheet.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _AiSheetsFakeDietPatternService implements IDietAdvisorService {
  int requestedDays = 0;
  bool requestedForceRefresh = false;
  final DietPatternInsight insightToReturn;

  _AiSheetsFakeDietPatternService(this.insightToReturn);

  @override
  Future<DietPatternInsight> getDietPatternInsights({
    int days = 7,
    bool forceRefresh = false,
    String? language,
  }) async {
    requestedDays = days;
    requestedForceRefresh = forceRefresh;
    return insightToReturn;
  }
}

Widget _wrapOpener(
  void Function(BuildContext context) onOpen, {
  String label = 'Open Sheet',
  Locale? locale,
}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: locale != null ? AppLocalizations.localizationsDelegates : null,
    supportedLocales:
        locale != null ? AppLocalizations.supportedLocales : const <Locale>[Locale('en', 'US')],
    home: Scaffold(
      body: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => onOpen(context),
          child: Text(label),
        ),
      ),
    ),
  );
}

void main() {
  group('AiDietPatternSheet Widget Tests', () {
    testWidgets('renders bento cards, summary, and lists', (tester) async {
      final sampleInsight = DietPatternInsight(
        daysAnalyzed: 7,
        fatInsight: 'Modera aceites de freír y frituras.',
        proteinInsight: 'Asegura proteína magra en cada comida.',
        fiberInsight: 'Incrementa vegetales y legumbres.',
        sodiumInsight: 'Modera embutidos y quesos.',
        visualHandMenu: const [
          'Desayuno: 2 huevos + 1 rebanada integral',
          'Almuerzo: Pechuga a la plancha + ensalada mixta',
        ],
        suggestedSwaps: const [
          'Cambia embutidos por pavo horneado.',
          'Sustituye mayonesa por yogur griego.',
        ],
        generalSummary: 'Tus patrones muestran una buena base.',
        analyzedAt: DateTime(2026, 11, 17),
      );
      final service = _AiSheetsFakeDietPatternService(sampleInsight);

      await tester.pumpWidget(
        _wrapOpener((context) {
          AiDietPatternSheet.show(context, initialDays: 7, service: service);
        }),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Diagnóstico de Hábitos IA'), findsOneWidget);
      expect(find.text('7 días'), findsWidgets);
      expect(find.text('14 días'), findsOneWidget);
      expect(find.text('30 días'), findsOneWidget);
      expect(find.text('Tus patrones muestran una buena base.'), findsOneWidget);
      expect(find.text('GRASAS Y ACEITES'), findsOneWidget);
      expect(find.text('Modera aceites de freír y frituras.'), findsOneWidget);
      expect(find.text('PROTEÍNA Y METAS'), findsOneWidget);
      expect(find.text('Asegura proteína magra en cada comida.'), findsOneWidget);
      expect(find.text('FIBRA Y VEGETALES'), findsOneWidget);
      expect(find.text('CONTROL DE SODIO'), findsOneWidget);
      expect(find.text('Desayuno: 2 huevos + 1 rebanada integral'), findsOneWidget);
      expect(find.text('Cambia embutidos por pavo horneado.'), findsOneWidget);

      await tester.tap(find.text('14 días'));
      await tester.pumpAndSettle();
      expect(service.requestedDays, equals(14));

      await tester.tap(find.byTooltip('Actualizar auditoría'));
      await tester.pumpAndSettle();
      expect(service.requestedForceRefresh, isTrue);
    });
  });

  group('MasterPromptBottomSheet Widget Tests', () {
    testWidgets('renders tabs, preview, and editor', (tester) async {
      final profile = UserProfile(
        id: 'test_user',
        name: 'Tester',
        age: 30,
        gender: 'male',
        height: 180.0,
        weight: 75.0,
        activityLevel: 'moderate',
        bodyGoal: 'maintenance',
        estimatedSteps: 8000,
        bmr: 1700.0,
        tdee: 2300.0,
        targetCalories: 2300.0,
        targetProtein: 150.0,
        targetCarbs: 250.0,
        targetFat: 65.0,
        masterPrompt: 'Prompt de prueba personalizado',
        updatedAt: DateTime(2026, 10, 10),
      );
      String? savedPrompt;

      await tester.pumpWidget(
        _wrapOpener(
          (context) {
            MasterPromptBottomSheet.show(
              context,
              profile: profile,
              onSaved: (val) => savedPrompt = val,
            );
          },
          locale: const Locale('es'),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Prompt Maestro'), findsOneWidget);
      expect(find.text('Resumen Bento'), findsOneWidget);
      expect(find.text('Editor de Prompt'), findsOneWidget);
      expect(find.byIcon(Icons.copy_rounded), findsWidgets);
      expect(find.text('Prompt de prueba personalizado'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.copy_rounded).first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Editor de Prompt'));
      await tester.pumpAndSettle();

      final textFieldFinder = find.byType(TextFormField);
      expect(textFieldFinder, findsOneWidget);

      expect(find.text('Restaurar por Defecto'), findsOneWidget);
      await tester.tap(find.text('Restaurar por Defecto'));
      await tester.pumpAndSettle();

      await tester.enterText(textFieldFinder, 'Prompt modificado por el usuario');
      await tester.pumpAndSettle();

      expect(find.text('Guardar Prompt'), findsOneWidget);
      await tester.tap(find.text('Guardar Prompt'));
      await tester.pumpAndSettle();

      expect(savedPrompt, equals('Prompt modificado por el usuario'));
      expect(find.text('Prompt Maestro'), findsNothing);
    });

    testWidgets('renders accurately in English', (tester) async {
      final profile = UserProfile(
        id: 'test_user_en',
        name: 'Tester EN',
        age: 25,
        gender: 'female',
        height: 165.0,
        weight: 60.0,
        activityLevel: 'sedentary',
        bodyGoal: 'deficit',
        estimatedSteps: 5000,
        bmr: 1300.0,
        tdee: 1600.0,
        targetCalories: 1300.0,
        targetProtein: 100.0,
        targetCarbs: 140.0,
        targetFat: 40.0,
        masterPrompt: 'Initial prompt EN',
        updatedAt: DateTime(2026, 10, 10),
      );

      await tester.pumpWidget(
        _wrapOpener(
          (context) {
            MasterPromptBottomSheet.show(context, profile: profile, onSaved: (_) {});
          },
          label: 'Open',
          locale: const Locale('en'),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Master Prompt'), findsOneWidget);
      expect(find.text('Bento Summary'), findsOneWidget);
      expect(find.text('Prompt Editor'), findsOneWidget);
      expect(find.text('BIOMETRICS'), findsOneWidget);
      expect(find.text('TDEE EXPENDITURE'), findsOneWidget);
      expect(find.text('CALORIE BUDGET'), findsOneWidget);
      expect(find.text('ACTIVE ADVISOR PROMPT'), findsOneWidget);

      await tester.tap(find.text('Prompt Editor'));
      await tester.pumpAndSettle();

      expect(find.text('Restore Default'), findsOneWidget);
      expect(find.text('Save Prompt'), findsOneWidget);
    });
  });

  group('ClinicalExportDialog Widget Tests', () {
    testWidgets('renders dialog with range choices', (tester) async {
      await tester.pumpWidget(
        _wrapOpener(
          (context) {
            showClinicalExportDialog(context);
          },
          label: 'Open Export Dialog',
        ),
      );

      await tester.tap(find.text('Open Export Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Reporte Clínico'), findsOneWidget);
      expect(find.text('CSV (Excel)'), findsOneWidget);
      expect(find.text('PDF Clínico'), findsOneWidget);
      expect(find.text('7 días'), findsOneWidget);
      expect(find.text('30 días'), findsOneWidget);
      expect(find.text('90 días'), findsOneWidget);
      expect(find.text('Histórico'), findsOneWidget);
      expect(find.text('Exportar CSV'), findsOneWidget);
      expect(find.text('Cerrar'), findsOneWidget);

      await tester.tap(find.text('PDF Clínico'));
      await tester.pumpAndSettle();
      expect(find.text('Exportar PDF'), findsOneWidget);

      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.text('Reporte Clínico'), findsNothing);
    });

    testWidgets('renders localized strings in English', (tester) async {
      await tester.pumpWidget(
        _wrapOpener(
          (context) {
            showClinicalExportDialog(context);
          },
          label: 'Open Export Dialog',
          locale: const Locale('en'),
        ),
      );

      await tester.tap(find.text('Open Export Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Clinical Report'), findsOneWidget);
      expect(find.text('Report format'), findsOneWidget);
      expect(find.text('CSV (Excel)'), findsOneWidget);
      expect(find.text('Clinical PDF'), findsOneWidget);
      expect(find.text('Time range:'), findsOneWidget);
      expect(find.text('Export CSV'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
    });

    test('boundary contract and invariant: fallback insight has non-empty safe sections', () {
      final boundary = DietPatternInsight.fallback(days: 0);
      final invariant = DietPatternInsight.fallback(days: 30);
      expect(boundary.daysAnalyzed, greaterThanOrEqualTo(0));
      expect(invariant.daysAnalyzed, equals(30));
      expect(invariant.generalSummary, isNotEmpty);
      expect(invariant.suggestedSwaps, isNotEmpty);
    });
  });
}
