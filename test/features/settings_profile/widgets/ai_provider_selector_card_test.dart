import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/models/gemini_model_info.dart';
import 'package:food_tracker/features/settings_profile/widgets/ai_provider_selector_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void main() {
  const sampleModels = [
    GeminiModelInfo(
      name: 'google/gemini-2.5-flash',
      displayName: 'Gemini 2.5 Flash (OpenRouter)',
      description: 'Fast multimodal model',
      isRecommended: true,
      recommendationLabel: 'Fast',
    ),
    GeminiModelInfo(
      name: 'openai/gpt-4o-mini',
      displayName: 'GPT-4o Mini (OpenRouter)',
      description: 'Balanced cost and vision',
      isRecommended: true,
      recommendationLabel: 'Fast',
    ),
  ];

  Widget buildHarness({
    required AiInferenceProvider activeProvider,
    String? apiKey,
    String? selectedModel,
    List<GeminiModelInfo> models = sampleModels,
    bool isLoadingModels = false,
    bool isOnlineModels = false,
    ValueChanged<AiInferenceProvider>? onSelectProvider,
    ValueChanged<String>? onSaveApiKey,
    ValueChanged<String>? onSelectModel,
    VoidCallback? onRefreshModels,
    Locale locale = const Locale('es'),
    ThemeMode themeMode = ThemeMode.dark,
    double width = 390,
  }) {
    return MaterialApp(
      locale: locale,
      themeMode: themeMode,
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeAnimationDuration: Duration.zero,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: SingleChildScrollView(
              child: AiProviderSelectorCard(
                activeProvider: activeProvider,
                apiKey: apiKey,
                selectedModel: selectedModel ?? activeProvider.defaultModel,
                models: models,
                isLoadingModels: isLoadingModels,
                isOnlineModels: isOnlineModels,
                onSelectProvider: onSelectProvider ?? (_) {},
                onSaveApiKey: onSaveApiKey ?? (_) {},
                onSelectModel: onSelectModel ?? (_) {},
                onRefreshModels: onRefreshModels ?? () {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('AiProviderSelectorCard', () {
    testWidgets('renders all four provider chips and Gemini note when active', (tester) async {
      await tester.pumpWidget(buildHarness(activeProvider: AiInferenceProvider.gemini));
      await tester.pumpAndSettle();

      for (final provider in AiInferenceProvider.values) {
        expect(find.text(provider.displayName), findsOneWidget);
      }
      expect(find.text('Decision Gate y Thinking activos.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('invokes onSelectProvider for OpenRouter, OpenCode Go and OpenCode API', (tester) async {
      final selected = <AiInferenceProvider>[];
      await tester.pumpWidget(buildHarness(
        activeProvider: AiInferenceProvider.gemini,
        onSelectProvider: selected.add,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenRouter'));
      await tester.tap(find.text('OpenCode Go'));
      await tester.tap(find.text('OpenCode API'));
      await tester.pumpAndSettle();

      expect(selected, equals([
        AiInferenceProvider.openRouter,
        AiInferenceProvider.openCodeGo,
        AiInferenceProvider.openCodeApi,
      ]));
    });

    testWidgets('shows non-Gemini note and handles save/delete/toggle/refresh callbacks', (tester) async {
      String? savedKey;
      bool refreshed = false;

      await tester.pumpWidget(buildHarness(
        activeProvider: AiInferenceProvider.openRouter,
        apiKey: 'sk-or-existing',
        onSaveApiKey: (k) => savedKey = k,
        onRefreshModels: () => refreshed = true,
      ));
      await tester.pumpAndSettle();

      expect(find.text('Decision Gate y Thinking solo aplican a Gemini.'), findsOneWidget);
      expect(find.text('Catálogo offline'), findsOneWidget);

      TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isTrue);
      expect(field.controller?.text, equals('sk-or-existing'));

      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pumpAndSettle();
      field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isFalse);

      await tester.enterText(find.byType(TextField), '  sk-or-new  ');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(savedKey, equals('sk-or-new'));

      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      expect(refreshed, isTrue);

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(savedKey, equals(''));
    });

    testWidgets('opens model picker sheet and invokes onSelectModel', (tester) async {
      String? pickedModel;
      await tester.pumpWidget(buildHarness(
        activeProvider: AiInferenceProvider.openRouter,
        selectedModel: 'google/gemini-2.5-flash',
        isOnlineModels: true,
        onSelectModel: (m) => pickedModel = m,
      ));
      await tester.pumpAndSettle();

      expect(find.text('Catálogo en línea'), findsOneWidget);
      await tester.tap(find.text('Gemini 2.5 Flash (OpenRouter)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('GPT-4o Mini (OpenRouter)'));
      await tester.pumpAndSettle();
      expect(pickedModel, equals('openai/gpt-4o-mini'));
    });

    testWidgets('renders English copy cleanly', (tester) async {
      await tester.pumpWidget(buildHarness(
        activeProvider: AiInferenceProvider.openCodeGo,
        locale: const Locale('en'),
        apiKey: 'oc-key',
      ));
      await tester.pumpAndSettle();

      expect(find.text('AI Provider'), findsOneWidget);
      expect(find.text('Decision Gate and Thinking apply to Gemini only.'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    testWidgets('updates key field on provider change and disposes cleanly', (tester) async {
      await tester.pumpWidget(buildHarness(
        activeProvider: AiInferenceProvider.openRouter,
        apiKey: 'key-openrouter',
      ));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, equals('key-openrouter'));

      await tester.pumpWidget(buildHarness(
        activeProvider: AiInferenceProvider.openCodeApi,
        apiKey: 'key-opencode',
      ));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, equals('key-opencode'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('zero overflow at 320dp in light and dark themes', (tester) async {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        for (final provider in AiInferenceProvider.values) {
          await tester.pumpWidget(buildHarness(
            activeProvider: provider,
            apiKey: provider.isOpenAiCompatible ? 'sk-long-provider-key-12345' : null,
            themeMode: mode,
            width: 320,
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Overflow in $mode for $provider');
        }
      }
    });
  });
}
