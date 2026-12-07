---
tipo: implementation_plan
proyecto: App_Food_Tracker
iteracion: v1.6.0
estado: borrador
fecha: 2026-12-07
tags: [proyecto, planning, v1-6-0, v1-7-0-backlog, ui-ux, bento-grid, flutter, vsa, modular-ui]
---

# 🎨 Plan de Implementación v1.6.0 (Podado & Modular): Refinamiento Visual Bento, Macros Apilados y Ergonomía de Comidas

> **Nota de Gobernanza (Actualizado 2026-12-07):** Este plan fue podado tras la auditoría de `v1.5.3` para ejecutarse **después** del parche urgente de inferencia (`v1.5.4`). Conserva el resumen ejecutivo de la Matriz de Decisión de diseño (eliminando la disección cruda de 26 recursos de `Diseño/`), mantiene en **`v1.6.0`** únicamente las **Fases 1, 3 y 4** actualizadas a las rutas VSA reales y presupuesto `< 300 LoC`, y traslada al **Backlog `v1.7.0`** las especificaciones concretas de las antiguas Fases 2, 5 y 6.

---

## ⚖️ 1. Matriz de Decisión (Resumen Ejecutivo: Qué Incorporar vs Qué Descartar)

| Aspecto de Diseño | Decisión | Ciclo | Fundamento Técnico y UX |
| :--- | :--- | :--- | :--- |
| **Sombras Difusas Multinivel y Esquinas 20–22dp** | ✅ **INCORPORAR** | `v1.6.0` | La app actual usa bordes planos de 1px; añadir sombras difusas tenues (`blurRadius: 18`, opacidad 4–6% en modo claro) aporta profundidad táctil sin recargar. |
| **Barra de Macros Multi-Segmentada Apilada** | ✅ **INCORPORAR** | `v1.6.0` | Muestra la proporción calórica real de Proteínas, Carbohidratos y Grasas en una sola barra apilada junto al anillo diario. |
| **Franja Semanal con Cápsula Invertida y Punto** | ✅ **INCORPORAR** | `v1.6.0` | Refuerza el contraste del día activo en `WeekCalendarStrip` con cápsula invertida y punto indicador luminoso debajo. |
| **Dial Circular con Ticks para Ayuno Intermitente** | ✅ **INCORPORAR** | `v1.6.0` | Mejora la lectura del tiempo restante en `FastingTrackerView` mediante marcas radiales perimetrales (`CustomPainter` extraído). |
| **Tarjetas de Comidas con Acento Lateral y Fotos 52dp** | ✅ **INCORPORAR** | `v1.6.0` | Sube miniaturas de `44dp` a `52dp` (`BorderRadius.circular(12)`) y añade franja de acento lateral (4dp) por momento del día. |
| **Sticky Bottom Action Dock en Detalle de Comidas** | ✅ **INCORPORAR** | `v1.6.0` | Fija guardar/eliminar en `SafeArea` inferior sin exigir scroll hasta el final de listas largas de ingredientes. |
| **Barra de Navegación Flotante en Cápsula (`VeFloatingBottomDock`)** | ✅ **INCORPORAR** | `v1.7.0` | Mejora ergonomía táctil a 1 mano frente a iconos en AppBar superior, pero requiere reescribir el shell de navegación y deep links. |
| **Ajustes Agrupados estilo iOS (3 Contenedores)** | ✅ **INCORPORAR** | `v1.7.0` | Consolida 12+ bloques dispersos en `SettingsProfileView` en 3 contenedores limpios con divisores hairline y chevrones. |
| **Modal de Grabación de Voz (`Wavelogs`) con Onda y Cronómetro** | ✅ **INCORPORAR** | `v1.7.0` | Sustituye el `AlertDialog` por un Bottom Sheet con onda acústica, cronómetro tabular y transcripción en vivo (requiere paquetes de audio en `pubspec.yaml`). |
| **Onboarding Stories, Pre-Permisos, Ruedas, Dynamic Island & Sellos** | ✅ **INCORPORAR** | `v1.7.0` | Reduce fricción biométrica y mejora aceptación de permisos, pero exige extraer múltiples sub-widgets y añadir `permission_handler`. |
| **Fotografías de Modelos Fitness en Tarjetas Hero** | ❌ **DESCARTAR** | — | Desvía el foco de una app de nutrición local-first y añade peso innecesario a los assets. |
| **Efectos Neumórficos Extremos (Bisel y Doble Sombra)** | ❌ **DESCARTAR** | — | Problemas de contraste y accesibilidad bajo luz solar o pantallas de bajo brillo. |
| **Alertas Calóricas Punitivas en Rojo Saturado** | ❌ **DESCARTAR** | — | El lenguaje visual debe ser empático; los excesos usan acentos cálidos terracota/ámbar sin tonos alarmistas. |

---

## 🛠️ 2. Alcance Activo `v1.6.0` (Fases 1, 3 y 4 — VSA & `< 300 LoC`)

```text
Fase 1: Tokens de Diseño & Profundidad Táctil (`theme_manager.dart` + `ve_card.dart`)
  │
  ├──> Fase 3: Dashboard Bento & Resumen Diario (`DailyCalorieSummaryCard`, `WeekCalendarStrip`, `FastingTrackerView`)
  │
  └──> Fase 4: Listado de Comidas & Detalle (`MealSectionCard`, `MealDetailView` Sticky Dock)
```

### 🎨 Fase 1: Tokens de Diseño y Profundidad Táctil
1. **Elevación y Sombras Difusas en `lib/core/ui/components/ve_card.dart` (52 LoC):**
   - Añadir parámetro opcional de elevación táctil (`enableShadow`):
     - Modo Claro: `BoxShadow(color: Color(0x06000000), blurRadius: 18, offset: Offset(0, 4))`.
     - Modo Oscuro: borde sutil `Color(0xFF27272A)` (`AppColors.border(context)`) y fondo `Color(0xFF121215)`.
2. **Tokens y Paleta de Comidas en `lib/core/services/theme/theme_manager.dart` (266 LoC):**
   - Evaluar incremento de `AppColors.cardRadius` (`20.0` -> `22.0`).
   - Definir paleta de acentos por momento del día (`Desayuno` `#F59E0B`, `Almuerzo` `#F97316`, `Cena` `#6366F1`, `Snack` `#10B981`, `Agua` `#06B6D4`, fondos pastel con opacidad `0.12` en contenedores de `12dp`) **extrayendo un archivo dedicado** (`lib/core/services/theme/meal_accent_palette.dart`) para mantener `theme_manager.dart` `< 300 LoC`.

### 🍱 Fase 3: Dashboard y Resumen Diario
1. **Barra Multi-Segmentada de Macros en `lib/features/dashboard/widgets/daily_calorie_summary_card.dart` (171 LoC):**
   - Reutilizar la lógica calórica ya existente en `lib/core/models/macro_distribution.dart` (`proteinCalories`, `carbsCalories`, `fatCalories`) y el patrón visual validado en `lib/features/biometrics_weight/widgets/macro_distribution_bento_card.dart`.
   - Extraer la barra apilada + micro-píldoras de cumplimiento como widget atómico (`lib/features/dashboard/widgets/stacked_macro_bar.dart`) para mantener `daily_calorie_summary_card.dart` `< 220 LoC`.
   - Exponer proporciones calóricas de P/C/G desde `DashboardController` (`lib/features/dashboard/dashboard.controller.dart`, 251 LoC) / `DashboardState` (`dashboard.model.dart`, 252 LoC), sin ampliar el facade legado `MealController`.
2. **Refinamiento de `lib/features/dashboard/widgets/week_calendar_strip.dart` (114 LoC):**
   - Ya implementa cápsula invertida y `AnimatedContainer`; reforzar contraste del punto indicador luminoso (`AppColors.success` / primario) y jerarquía tipográfica (`< 150 LoC`).
3. **Dial Circular de Ayuno con Marcas Radiales:**
   - **Restricción crítica `< 300 LoC`:** `lib/features/dashboard/widgets/fasting_window_bento_card.dart` (11 LoC) delega en `lib/features/fasting_tracker/fasting_tracker.view.dart` (**293 LoC** — solo 7 líneas de margen).
   - **Extracción obligatoria:** Implementar el `CustomPainter` de marcas radiales perimetrales (ticks de reloj) en `lib/features/fasting_tracker/widgets/fasting_ticks_dial.dart` (`< 150 LoC`) e invocarlo desde `fasting_tracker.view.dart` sin aumentar líneas en el archivo principal.

### 🍽️ Fase 4: Listado de Comidas y Detalle
1. **Rediseño de Ítems en `lib/features/dashboard/widgets/meal_section_card.dart` (237 LoC):**
   - Franja vertical de acento de `4dp` en el borde izquierdo para identificar el momento del día.
   - Miniatura fotográfica ampliada de `44x44` a `52x52dp` con `BorderRadius.circular(12)`.
   - Formato de macros unificado: `420 kcal · 32g P · 45g C · 12g G`.
   - **Extracción obligatoria `< 300 LoC`:** Extraer `_buildMealTile` a `lib/features/dashboard/widgets/meal_tile_card.dart` (`< 160 LoC`) para mantener `meal_section_card.dart` `< 200 LoC`.
2. **Sticky Bottom Action Dock en `lib/features/food_entry/meal_detail.view.dart` (287 LoC):**
   - **Restricción crítica `< 300 LoC`:** `meal_detail.view.dart` está en **287 LoC** (13 líneas de margen).
   - **Extracción obligatoria:** Crear `lib/features/food_entry/widgets/meal_sticky_action_dock.dart` (`< 120 LoC`) con `SafeArea`, botón secundario de eliminar/cancelar y botón primario en píldora para guardar, montándolo en `Scaffold.bottomNavigationBar` de `MealDetailView`.
   - Opcional en widget separado (`< 100 LoC`): banner suave de advertencia nutricional en tono cálido terracota/ámbar (nunca rojo punitivo saturado).
   - Nota: `MealDetailView` ya integra `FittedBox` en `meal_macro_chips_row.dart` (`v1.5.2`) y `AiDietPatternSheet` en `what_to_eat_sheet.dart` (`v1.5.3`).

---

## 📋 3. Reglas de Ejecución para `v1.6.0`
- **Respetar VSA + Micro-MVC:** Todo nuevo widget debe vivir en `lib/features/<slice>/widgets/` o `lib/core/ui/components/` (prohibido reintroducir `lib/widgets/` o `lib/screens/`).
- **Límite duro `< 300 LoC`:** 0 archivos `>= 300 LoC` en `lib/`; validar con `flutter analyze` (0 issues, 0 `// ignore`) y `flutter test`.
- **Verificación visual:** Auditar contrastes WCAG AA en claro/oscuro y cero `RenderFlex overflow` a `320px–360px` de ancho.

---

## ⏳ 4. Backlog Diferido a `v1.7.0` (Especificaciones Concretas Preservadas)

Los siguientes bloques se difieren a **`v1.7.0`** porque implican reescritura de navegación global, nuevas dependencias nativas en `pubspec.yaml` o extracción multi-archivo sobre vistas que ya rozan las `300 LoC`:

### 🧭 A. Antigua Fase 2 — `VeFloatingBottomDock` y Shell de Navegación
1. **Construcción del Widget `VeFloatingBottomDock` (`lib/core/ui/components/ve_floating_bottom_dock.dart`, `< 200 LoC`):**
   - Barra flotante en cápsula anclada sobre el `SafeArea` inferior con fondo translúcido (`BackdropFilter` sigma `16`) o píldora oscura sólida (`#111111` / `AppColors.surfaceSubtle`) con sombra difusa profunda.
   - 4 destinos de navegación: **Hoy (`DashboardView`)**, **Métricas (`MetricsScreen`)**, **Despensa (`PantryInventoryView`)**, **Ajustes (`SettingsProfileView`)**.
   - Pestaña activa renderizada como cápsula sólida con icono y etiqueta contrastada; **FAB circular flotante** independiente a la derecha del dock para escaneo rápido / registro de comida.
2. **Reorganización del Shell y AppBar (`dashboard.view.dart` 283 LoC & `dashboard_header.view.dart` 45 LoC):**
   - Retirar botones de navegación redundantes (`Metrics`, `Settings`) del `DashboardHeaderView`, manteniendo únicamente saludo empático, fecha y `StreakBadge`.
   - Migrar deep links (`_handleWidgetDeepLink` en `dashboard.view.dart`) y navegación actual basada en `Navigator.push` hacia cambio de pestaña reactivo sin romper back-stack ni widget tests.

### ⚙️ B. Antigua Fase 5 — Ajustes Agrupados estilo iOS y Grabación de Voz `Wavelogs`
1. **Agrupación de Ajustes en `lib/features/settings_profile/settings_profile.view.dart` (267 LoC):**
   - Consolidar las 12+ tarjetas dispersas actuales en **3 contenedores blancos/zinc redondeados (`20dp`)** con divisores hairline (`0.5dp`), iconos en círculo tonal, subtítulos, switches y valores alineados a la derecha con chevron (`>`):
     - *Grupo 1 — Conexión IA y Cuota:* Estado de API Key Gemini, modelo seleccionado, nivel de pensamiento y medidor de cuota/contexto.
     - *Grupo 2 — Preferencias y Metas:* Metas calóricas diarias, tema visual y selector de idioma.
     - *Grupo 3 — Almacenamiento y Sistema:* Copias de seguridad locales (SAF), mantenimiento SQLite (`VACUUM`), poda de fotos y versión de la app.
   - Extraer cada grupo a un sub-widget en `lib/features/settings_profile/widgets/` para cumplir `< 300 LoC`.
2. **Rediseño de `lib/features/dashboard/widgets/voice_meal_recording_dialog.dart` (200 LoC):**
   - Transformar el `AlertDialog` en un **Bottom Sheet estilo Wavelogs**: badge superior `• RECORDING` parpadeante, onda acústica orgánica animada con gradiente coral/naranja, cronómetro digital tabular en números grandes (`00:05`), tarjeta de transcripción en tiempo real (`LIVE TRANSCRIPTION`) y botones duales en cápsula (`Pause` y `Stop`).
   - **Prerrequisito técnico:** Añadir y testear dependencia nativa de captura de audio/dictado en `pubspec.yaml` (ej. `record` / `speech_to_text`) y permisos de micrófono en Android/Windows.

### 🌟 C. Antigua Fase 6 — Onboarding Táctil, Pre-Permisos, Tarjetas IA Lavanda & Dynamic Island
1. **Onboarding (`lib/features/settings_profile/onboarding.view.dart` 268 LoC & `onboarding_biometrics_step.dart` 262 LoC):**
   - **Barra de Progreso Segmentada tipo Stories:** Reemplazar `LinearProgressIndicator` del AppBar por 4 segmentos horizontales animados.
   - **Paso de Pre-Permisos Contextual:** Tarjeta agrupada explicando el beneficio para el usuario de Cámara (visión artificial de alimentos) y Notificaciones (ayuno/comidas) con checks verdes y CTA ancho antes de disparar los diálogos nativos del SO (*Prerrequisito:* añadir `permission_handler` en `pubspec.yaml`).
   - **Ruedas Selectoras Biométricas y Dial de Metas:** Sustituir `TextEditingController` numéricos por selectores táctiles suaves (`CupertinoPicker` / diales extraídos en sub-widgets `< 200 LoC`) para edad, peso y estatura, más contador numérico animado (`VeAnimatedCounter`).
   - **Sellos Coleccionables de Hitos:** Recompensa visual tipo sello al registrar la primera comida o alcanzar rachas clave.
2. **Tarjetas de Insights IA & Dynamic Island (`analysis_progress_banner.dart`, 293 LoC):**
   - **Tarjetas de Insight Lavanda:** Presentar el análisis de Gemini con fondo lavanda suave, icono sparkles y etiqueta de confianza.
   - **Dynamic Island Dot Matrix & Live Timer:** Cápsula flotante negra (`#000000`) con matriz de puntos LED oscilantes + cronómetro (`0:00`) para análisis de IA en segundo plano o estado de ayuno activo, implementada como overlay/widget independiente (sin ampliar `analysis_progress_banner.dart`, ya en 293 LoC).
