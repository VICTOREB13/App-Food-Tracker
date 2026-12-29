---
title: Sistema de Diseño
tipo: design_system
proyecto: App_Food_Tracker
estado: activo
fecha: 2026-12-29
tags: [proyecto, design-system, tokens, componentes, vsa, accesibilidad]
---

# Sistema de Diseño

Sistema visual de Victor Engineer - Food Tracker para móvil, escritorio y web. Los tokens se definen en `lib/core/services/theme/theme_manager.dart` (`ThemeManager`, `AppColors`), `lib/core/services/theme/app_theme_data.dart` (`AppTheme`), `lib/core/services/theme/app_typography.dart` (`AppTypography`) y `lib/core/services/theme/meal_accent_palette.dart` (`MealAccentPalette`, `MealAccentStyle`), y los componentes viven en la arquitectura Vertical Slice: primitivas compartidas en `lib/core/ui/components/` y widgets específicos en `lib/features/<slice>/widgets/`.

Documentos relacionados: [Visión general](../project_overview.md) · [Arquitectura](./architecture.md).

## Tokens

### Modos y persistencia

`ThemeManager` es un `ChangeNotifier` singleton con `ThemeMode.dark` como valor inicial. Persiste la preferencia en `SharedPreferences` bajo la clave `preferred_theme_mode` con los valores `dark` (por defecto), `light` y `system`; expone `loadTheme()`, `setThemeMode(mode)`, `toggleTheme()` e `isEffectiveDark(context)` (respeta `ThemeMode.system`). `AppColors.isDark(context)` consulta `Theme.of(context).brightness` para resolver todos los colores dependientes del tema.

### Paleta base (oscuro / claro, WCAG AA >= 4.5:1)

| Token | Oscuro | Claro | Uso |
| --- | --- | --- | --- |
| `AppColors.background(context)` | `#09090B` | `#FAFAFA` | Fondo de scaffold y AppBar |
| `AppColors.surface(context)` | `#121215` | `#FFFFFF` | Tarjetas, hojas y campos rellenos |
| `AppColors.surfaceSubtle(context)` | `#18181B` | `#F4F4F5` | Superficies elevadas, snackbars y fondos de contraste |
| `AppColors.border(context)` | `#27272A` | `#E4E4E7` | Bordes de 1 px y divisores |
| `AppColors.textPrimary(context)` | `#FAFAFA` | `#09090B` | Títulos y cuerpo principal |
| `AppColors.textSecondary(context)` | `#A1A1AA` | `#52525B` | Texto de apoyo y etiquetas |
| `AppColors.textMuted(context)` | `#94949E` | `#52525B` | Metadatos y texto terciario |

### Superficies semánticas IA (familia lavanda)

| Token | Oscuro | Claro | Uso |
| --- | --- | --- | --- |
| `AppColors.aiAccent` | `#8B5CF6` | `#8B5CF6` | Acento principal de funciones IA |
| `AppColors.aiSurface(context)` | `#1E1B2E` | `#F5F3FF` | Fondo de tarjetas `VeAiInsightCard` y hojas IA |
| `AppColors.aiBorder(context)` | `#3B2F63` | `#DDD6FE` | Borde de 1 px para bloques IA |
| `AppColors.primaryFill` | `#B91C1C` | `#B91C1C` | Relleno sólido AA con texto blanco (`6.47:1`) |
| `AppColors.successFill` | `#047857` | `#047857` | Relleno sólido AA de éxito con texto blanco (`5.48:1`) |
| `AppColors.aiFill` | `#6D28D9` | `#6D28D9` | Relleno sólido AA lavanda con texto blanco (`6.99:1`) |
| `AppColors.warningText(context)` | `#FCD34D` | `#92400E` | Texto de aviso con contraste WCAG AA |
| `AppColors.aiText(context)` | `#C4B5FD` | `#5B21B6` | Etiquetas y encabezados IA con contraste WCAG AA |

`AppColors.textForAccent(context, accent)` devuelve el tono oscurecido en modo claro para asegurar legibilidad WCAG AA sobre fondos claros (`#047857`, `#B45309`, `#0369A1`, `#0E7490`, `#C2410C`, `#B91C1C`, `#6D28D9`).

### Colores de marca y semántica nutricional

| Constante | Hex | Semántica |
| --- | --- | --- |
| `AppColors.primary`, `primaryLight`, `crimson` | `#EF4444` | Acento carmesí de marca, foco y acciones principales |
| `AppColors.primaryDark` | `#991B1B` | Variante profunda del acento |
| `AppColors.calories`, `proteinCoral` | `#EF4444` | Calorías y alertas de proteína |
| `AppColors.caloriesFlame` | `#F97316` | Llama y progreso calórico |
| `AppColors.protein` | `#10B981` | Macronutriente proteína y éxito |
| `AppColors.carbs` | `#F59E0B` | Macronutriente carbohidratos |
| `AppColors.carbsAmber` | `#EAB308` | Matiz ámbar de carbohidratos |
| `AppColors.fat` | `#0EA5E9` | Macronutriente grasas |
| `AppColors.fatSapphire` | `#3B82F6` | Matiz zafiro de grasas |
| `AppColors.water` | `#06B6D4` | Hidratación |
| `AppColors.success` | `#10B981` | Confirmaciones y estados cumplidos |
| `AppColors.portion` | `#8B5CF6` | Porciones y vajilla calibrada |

**Reglas de color:** los colores dependientes del tema se obtienen siempre con helpers de `AppColors`; los colores semánticos de macros se aplican de forma consistente en tarjetas, chips y gráficos; la opacidad se aplica con `.withValues(alpha: ...)` y no con el método obsoleto `.withOpacity(...)`.

### Acentos por tipo de comida (`MealAccentPalette`)

Definidos en `lib/core/services/theme/meal_accent_palette.dart` mediante `MealAccentPalette.forMealType(mealType)`, devolviendo `MealAccentStyle` (`accent`, `tint` al 12 % de opacidad e `icon`) con normalización bilingüe ES/EN:

| Tipo de comida | Token | Hex | Icono |
| --- | --- | --- | --- |
| Desayuno / Breakfast | `MealAccentPalette.breakfast` | `#F59E0B` | `Icons.wb_sunny_outlined` |
| Almuerzo / Lunch | `MealAccentPalette.lunch` | `#F97316` | `Icons.restaurant_outlined` |
| Cena / Dinner | `MealAccentPalette.dinner` | `#6366F1` | `Icons.nightlight_round_outlined` |
| Snack / Merienda (fallback) | `MealAccentPalette.snack` | `#10B981` | `Icons.cookie_outlined` |
| Agua / Water | `MealAccentPalette.water` | `#06B6D4` | `Icons.water_drop_outlined` |

### Tipografía

- **Familia principal (local-first):** `Allo` (SIL OFL-1.1), empaquetada en `lib/assets/fonts/` en 5 pesos estáticos OTF (`400` Regular, `500` Medium, `600` SemiBold, `700` Bold, `800` ExtraBold) y registrada en `LicenseRegistry` desde `lib/assets/fonts/OFL.txt`. No requiere descargas en tiempo de ejecución.
- **Helpers centralizados:** `lib/core/services/theme/app_typography.dart` (`AppTypography`).
  - **Títulos y cifras (`AppTypography.display`):** `displayLarge` y `displayMedium` (peso `bold`) y `titleLarge`/`titleMedium` (peso `w600`), con `textPrimary`.
  - **Cuerpo y controles (`AppTypography.body`):** `bodyLarge` (`textPrimary`), `bodyMedium` (`textSecondary`), `bodySmall` (`textMuted`), etiquetas de chips a 12 px y snackbars a 13 px.
  - **Contadores tabulares (`AppTypography.numeric`):** `Allo` con `FontFeature.tabularFigures()` para métricas y contadores alineados.
  - **Monoespaciado (`AppTypography.mono`):** `monospace` del sistema únicamente para identificadores de modelo IA y editor del master prompt.
- Las cifras métricas animadas usan `VeAnimatedCounter`; los títulos de pantalla son cortos y directos.

### Espaciado, radios y elevación

| Token / regla | Valor |
| --- | --- |
| Padding de página | 16 px |
| Separación entre tarjetas y bloques | 12 px |
| Radio de tarjeta (`AppColors.cardRadius`) | 22 px |
| Radio de píldora (`AppColors.pillRadius`) | 32 px |
| Radio de contenedor de icono (`AppColors.iconRadius`) | 14 px |
| Radio de campo de texto | 10 px |
| Radio de snackbar | 12 px |
| Radio de chip | 8 px |
| Bordes | 1 px con `AppColors.border`; foco de input con `AppColors.primary` a 1.5 px |
| Elevación y sombra | Elevación Material 0; en modo claro `VeCard` (`enableShadow: true`) y `WeekCalendarStrip` aplican una sombra difusa sutil (`Color(0x06000000)`, `blurRadius: 18`, `offset: (0, 4)`); en modo oscuro `boxShadow` es `null` y la jerarquía descansa en borde y contraste de superficie |
| Divisores | 1 px, `thickness: 1`, `space: 1` |

**Temas Material (`AppTheme.darkTheme` / `AppTheme.lightTheme`):**

- `ColorScheme`: `primary #EF4444`, `secondary #10B981`, `secondaryContainer #26EF4444`, `surface` según tema, `error #EF4444`, `onPrimary` blanco y `onSurface` con `textPrimary`.
- `CardThemeData`: color `surface`, radio `AppColors.cardRadius` (22 px), borde 1 px y elevación 0.
- `AppBarTheme`: fondo igual al scaffold, `elevation: 0`, `scrolledUnderElevation: 0`, título alineado a la izquierda e iconos en `textPrimary`.
- `InputDecorationTheme`: relleno en `surface`, padding horizontal 16 / vertical 14, radio 10 y borde enfocado `#EF4444` de 1.5 px.
- `SnackBarThemeData`: flotante, fondo `#18181B`, borde de 1 px, radio 12, texto `Allo` 13 px claro y acción `#EF4444`.
- `ChipThemeData`: fondo transparente, selección `#26EF4444`, borde de 1 px, radio 8, sin marca de verificación y etiqueta `Allo` 12 px.

### Movimiento e interacción

- `VeBounceable` aporta escala elástica al presionar (`scaleFactor` 0.96, 110 ms, `Curves.easeInOut`); las acciones táctiles clave disparan `HapticFeedback.lightImpact`.
- `VeAnimatedCounter` interpola cambios numéricos y `VeLoadingRing` comunica operaciones en curso.
- Las transiciones usan controladores breves (110 ms en `VeBounceable`, 280 ms en `DashboardFabMenu`) y se mantiene una sola acción protagonista por pantalla.

## Componentes

### Primitivas compartidas (`lib/core/ui/components/`)

| Archivo | Componente | Rol |
| --- | --- | --- |
| `lib/core/ui/components/ve_ai_insight_card.dart` | Tarjeta IA lavanda | Contenedor semántico con `aiSurface`, `aiBorder` y `aiText` para respuestas del asesor y bloques inteligentes. |
| `lib/core/ui/components/ve_bottom_sheet_scaffold.dart` | Hoja modal estándar | Radio superior `22`, borde `1 px`, drag handle `36×4`, `SafeArea(top: false)` y padding automático `viewInsets.bottom`. |
| `lib/core/ui/components/ve_dialog_header.dart` | Diálogo plano estándar | `VeDialogSurface` (`elevation: 0`, radio `22`, borde `1 px`) y `VeDialogHeader` con botón de cierre `>= 48 dp`. |
| `lib/core/ui/components/ve_floating_bottom_dock.dart` | Dock flotante inferior | Navegación de 4 pestañas envuelta en `RepaintBoundary`, superficie opaca (`0.96`/`0.97`, sin `BackdropFilter`), `AppColors.dockShadow`, objetivos `>= 48 dp` y `Semantics`. |
| `lib/core/ui/components/ve_card.dart` | Superficie de tarjeta | Contenedor base con padding de 16 px, radio `AppColors.cardRadius` (22 px), borde de 1 px en `AppColors.border`, sombra sutil en modo claro controlable con `enableShadow` (`boxShadow: null` en modo oscuro) y ripple carmesí cuando recibe `onTap`. |
| `lib/core/ui/components/ve_app_bar.dart` | Barra superior | Encabezado con título, subtítulo opcional, `VeLogo` opcional, acciones y fondo del scaffold. |
| `lib/core/ui/components/ve_bounceable.dart` | Envoltorio táctil | Feedback de escala al presionar (`scaleFactor` 0.96, 110 ms, `Curves.easeInOut`). |
| `lib/core/ui/components/ve_animated_counter.dart` | Contador animado | Presenta cifras de calorías y macros con transición suave. |
| `lib/core/ui/components/ve_loading_ring.dart` | Anillo de carga | Indicador de progreso y estados de espera de análisis. |
| `lib/core/ui/components/ve_logo.dart` | Marca | Isotipo SVG de Victor Engineer - Food Tracker con tamaño, radio, sombra y fondo transparente configurables. |
| `lib/core/ui/components/confirmation_dialog.dart` | Diálogo de confirmación | Confirmaciones destructivas con acción principal y cancelar. |
| `lib/core/ui/components/macro_indicator_chip.dart` | Chip de macro | Indicador compacto con color semántico de macronutriente. |
| `lib/core/ui/components/barcode_scanner_dialog.dart` | Escáner de código de barras | Modal de captura y búsqueda de productos. |
| `lib/core/ui/components/components.dart` | Barril | Exporta las primitivas compartidas. |

### Componentes por slice

**Dashboard (`lib/features/dashboard/`)**

- Vistas y control: `app_shell.view.dart` (contenedor principal con `IndexedStack` perezoso y `VeFloatingBottomDock`), `dashboard.view.dart`, `dashboard_header.view.dart`, `dashboard_bento_grid.view.dart`, `dashboard.controller.dart`.
- Widgets: `widgets/calories_hero_ring.dart` (anillo principal de calorías con porcentaje tabular), `widgets/daily_calorie_summary_card.dart`, `widgets/stacked_macro_bar.dart` (barra horizontal multi-segmentada de 8 dp con distribución calórica proporcional de macros y píldoras porcentuales tabulares), `widgets/macro_bento_card.dart`, `widgets/meal_section_card.dart` (cabecera con icono y acento de `MealAccentPalette`, sin divisores redundantes), `widgets/meal_tile_card.dart` (tarjeta compacta con franja lateral de acento de 4 dp, miniatura o icono de respaldo de 52 × 52 dp y línea unificada de macros `kcal · P · C · G/F`), `widgets/dashboard_fab_menu.dart` (menú `+`: foto con IA, galería, voz, video multiángulo `Multi-Angle`/`Multi-Angulo`, código de barras, registro manual, comida rápida, agua rápida y recomendación «¿Qué comer?»), `widgets/week_calendar_strip.dart` (tira semanal con sombra sutil en modo claro, números de día tabulares y punto indicador `5 × 5 dp`), `widgets/streak_badge.dart`, `widgets/date_selector_bar.dart`, `widgets/fasting_window_bento_card.dart`, `widgets/what_to_eat_banner_card.dart`, `widgets/voice_meal_recording_dialog.dart`, `widgets/voice/wavelogs_bottom_sheet.dart` (`wavelogs_sheet_sections.dart`, `waveform_painter.dart`, `voice_meal_analyzer.dart`), `widgets/quick_meal_dialog.dart`, `widgets/analysis_progress_banner.dart`, `widgets/analysis/dynamic_island_banner.dart` (LED pulsante envuelto en `RepaintBoundary`), `widgets/analysis/analysis_banner_actions.dart`, `widgets/api_key_prompt_dialog.dart`.
- Recomendaciones (`widgets/recommendations/`): `what_to_eat_sheet.dart`, `recommendation_sheet_header.dart`, `recommendation_dish_card.dart`, `recommendation_diagnostic_card.dart`, `recommendation_budget_summary.dart`, `category_selector_bar.dart`, `ai_diet_pattern_sheet.dart`.

**Registro de comidas (`lib/features/food_entry/`)**

- Vistas y control: `food_entry.view.dart`, `food_entry.controller.dart`, `meal_detail.view.dart`, `dishware_settings.view.dart`.
- Widgets: `widgets/meal_image_picker.dart`, `widgets/meal_image_card.dart`, `widgets/meal_form_fields.dart`, `widgets/meal_macro_chips_row.dart`, `widgets/meal_micronutrient_chips_row.dart`, `widgets/meal_nutrition_notice_banner.dart` (aviso suave en ámbar/terracota `#D97706` para comidas con `>= 900 kcal` o `>= 45 g` de grasa), `widgets/food_items_list_card.dart`, `widgets/food_item_editor_dialog.dart`, `widgets/meal_detail_actions.dart`, `widgets/meal_sticky_action_dock.dart` (barra inferior fija en `SafeArea` con acción principal píldora de 48 dp y botón secundario contextual Cancelar/Eliminar), `widgets/meal_save_button.dart`, `widgets/meal_ai_validation_chips.dart`, `widgets/meal_ai_reanalyze_button.dart`, `widgets/meal_analysis_pacing.dart`, `widgets/food_search_suggestions_list.dart`, `widgets/food_image_viewer_dialog.dart`.

**Biometría y métricas (`lib/features/biometrics_weight/`)**

- Vistas y control: `metrics.view.dart`, `biometrics_weight.view.dart`, `biometrics_weight.controller.dart`.
- Widgets: `widgets/weight_trend_bento_card.dart`, `widgets/weight_line_chart_painter.dart`, `widgets/weight_history_bento_card.dart`, `widgets/weight_chart_render_utils.dart`, `widgets/weekly_digest_card.dart`, `widgets/streak_compliance_bento_card.dart`, `widgets/quick_weight_entry_dialog.dart`, `widgets/quick_weight_adjuster_row.dart`, `widgets/macro_distribution_bento_card.dart`, `widgets/clinical_export_dialog.dart`, `widgets/calorie_compliance_bento_card.dart`.

**Ajustes, perfil y onboarding (`lib/features/settings_profile/`)**

- Vistas y control: `settings_profile.view.dart` (organizado en 3 grupos estilo iOS mediante `SettingsGroupCard` y `SettingsRowTile`), `changelog_timeline.view.dart` (línea de tiempo de versiones desde GitHub Releases), `user_profile.view.dart`, `onboarding.view.dart`, `settings_profile.controller.dart`.
- Ajustes (`widgets/`): `settings_group_card.dart`, `settings_row_tile.dart`, `ai_provider_selector_card.dart` (Gemini, OpenRouter, OpenCode Go y OpenCode API), `gemini_model_selector_card.dart`, `model_picker_bottom_sheet.dart`, `usda_api_key_card.dart`, `api_key_input_card.dart`, `daily_goals_card.dart`, `database_maintenance_card.dart`, `backup_card.dart`, `app_update_card.dart`, `in_app_update_dialog.dart`, `changelog_sections_view.dart`, `changelog_timeline_tile.dart`, `json_file_picker_dialog.dart`, `language_selector_card.dart`, `photo_pruning_card.dart`, `storage_mode_card.dart`, `settings_navigation_card.dart`.
- Onboarding (`widgets/onboarding/`): `onboarding_stories_bar.dart`, `onboarding_trust_seals.dart`, `onboarding_permissions_step.dart`, `biometric_wheel_picker.dart`, `onboarding_welcome_step.dart`, `onboarding_goal_step.dart`, `onboarding_biometrics_step.dart`, `onboarding_activity_step.dart`, `onboarding_bottom_nav.dart`.
- Perfil (`widgets/profile/`): `biometric_inputs_card.dart`, `activity_goal_selector_card.dart`, `metabolic_summary_bento_card.dart`, `metabolic_stat_tile.dart`, `master_prompt_bento_trigger.dart`, `master_prompt_bottom_sheet.dart`, `body_goal_option_tile.dart`, `activity_level_option_tile.dart`.

**Despensa (`lib/features/pantry_inventory/`)**

- Vistas y control: `pantry_inventory.view.dart`, `pantry_inventory.controller.dart`.
- Widgets: `widgets/pantry_item_tile.dart`, `widgets/pantry_item_editor_dialog.dart`, `widgets/pantry_consumption_dialog.dart`.

**Ayuno intermitente (`lib/features/fasting_tracker/`)**

- Vistas y control: `fasting_tracker.view.dart`, `fasting_tracker.controller.dart`; widgets: `widgets/fasting_ticks_dial.dart` (dial radial de 24 marcas con `CustomPainter` `FastingTicksPainter`, arco interior de progreso e icono central) y `widgets/fasting_session_dialogs.dart`; el resumen diario se presenta en el Dashboard mediante `widgets/fasting_window_bento_card.dart`.

**Respaldo (`lib/features/data_backup/`)**

- Vistas y control: `data_backup.view.dart`, `data_backup.controller.dart`; las acciones de entrada y salida se agrupan en `lib/features/settings_profile/widgets/backup_card.dart`.

### Reglas de composición

- **Bento grid:** `dashboard_bento_grid.view.dart` compone tarjetas de radio 22 (`AppColors.cardRadius`) con borde 1 px, sombra sutil solo en modo claro y separación de 12 px; cada tarjeta tiene una única idea dominante y una jerarquía de tres niveles como máximo (cifra, etiqueta, detalle).
- **Pantallas:** cada vista de slice coordina su controlador y delega la presentación en widgets de `widgets/`; las primitivas visuales compartidas solo residen en `lib/core/ui/components/`.
- **Tema:** los widgets leen colores con `AppColors.*(context)` y nunca duplican literales hexadecimales dependientes del tema.
- **Estados:** carga con `VeLoadingRing` o `analysis_progress_banner.dart`, vacío con mensaje y acción siguiente, error con una frase clara y acción de reintento.

### Microcopy (lenguaje llano)

- **Palabras prohibidas en la interfaz:** «holístico», «sinergia», «paradigma», «vanguardia», «viaje digital», «desbloquea el potencial», «solución integral», «catalizador», «experiencia transformadora», «empoderamiento», «revolucionario».
- **Encabezados:** máximo 5 palabras directas. **Subtítulos:** una sola línea.
- **CTA:** 1–2 palabras físicas y accionables («Guardar», «Eliminar», «Reintentar», «Agregar», «Abrir»).
- **Errores:** una frase clara sin jerga técnica ni signos de exclamación; indican qué pasó y cómo continuar.
- **Localización:** todo texto visible pasa por `AppLocalizations` (`lib/l10n/app_localizations.dart`) en español o inglés; no se codifican cadenas de UI en widgets.

### Presupuesto de código y estructura VSA

- Máximo **300 líneas** por archivo en slices VSA (`lib/features/<slice>/`) y vistas/widgets de UI; máximo **500 líneas** en archivos generales.
- Convención Micro-MVC por slice: `<slice>.view.dart`, `<slice>.controller.dart`, `<slice>.model.dart`, `<slice>.dart` (barril) y pruebas co-localizadas `<slice>_test.dart`.
- Cuando una vista o widget se aproxima al límite, se extraen subwidgets a `lib/features/<slice>/widgets/`; las primitivas reutilizables entre slices se promueven a `lib/core/ui/components/`.
- Los widgets de presentación no ejecutan consultas SQL ni llamadas HTTP directas; delegan en controladores y puertos.

### Accesibilidad y adaptabilidad (320–360 dp)

- **Anchos estrechos:** las vistas deben ser operables desde 320 dp y verse completas en 360 dp; usar layouts fluidos y envolver filas de chips con `Wrap` en lugar de alturas fijas.
- **Objetivos táctiles:** al menos 48 × 48 dp en botones, chips interactivos e iconos de acción, con `VeBounceable` como envoltorio de feedback cuando corresponda.
- **Texto escalable:** soportar escalado de texto del sistema sin recortar etiquetas ni desbordar tarjetas; permitir salto de línea en títulos y valores.
- **Contraste:** `textPrimary`, `textSecondary` y `textMuted` se combinan sobre `background`, `surface` o `surfaceSubtle`; el estado nunca depende solo del color (los chips de macros incluyen nombre y valor).
- **Semántica:** iconos sin texto llevan `tooltip` o `Semantics.label`; los anillos y gráficos (`CaloriesHeroRing`, `WeightLineChartPainter`) exponen una descripción textual del dato.
- **Zonas seguras:** respetar `SafeArea` en encabezados, hojas modales y menús flotantes; evitar contenido bajo la barra de gestos o el notch.
