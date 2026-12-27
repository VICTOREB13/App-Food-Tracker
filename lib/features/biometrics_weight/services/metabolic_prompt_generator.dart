import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/features/biometrics_weight/services/metabolic_calculator.dart';

/// Clinical Master Prompt synthesizer translating user biometrics and metabolic targets
/// into Markdown format for longitudinal coaching in `DietAdvisorService`.
class MetabolicPromptGenerator {
  /// Synthesizes the Master Prompt in Markdown format for `DietAdvisorService` coaching.
  static String generate(UserProfile profile, {String language = 'es'}) {
    final isEn = language.toLowerCase().startsWith('en');
    final isFemale = MetabolicCalculator.normalizeGender(profile.gender) == 'female';
    final genderDisplay = isEn
        ? (isFemale ? 'Female' : 'Male')
        : (isFemale ? 'Femenino' : 'Masculino');
    final activityDisplay = _formatActivityDisplay(profile.activityLevel, isEn: isEn);
    final goalDisplay = _formatGoalDisplay(profile.bodyGoal, isEn: isEn);

    final weightDisplay = (profile.weight % 1 == 0)
        ? profile.weight.toStringAsFixed(1)
        : profile.weight.toString();

    final buffer = StringBuffer();
    if (isEn) {
      buffer.writeln('# Diner Biological Context and Nutritional Goals\n');
      buffer.writeln('## 1. Biometric Data');
      buffer.writeln('- **Name**: ${profile.name?.trim().isNotEmpty == true ? profile.name : 'Diner'}');
      buffer.writeln('- **Age**: ${profile.age} years');
      buffer.writeln('- **Biological Sex**: $genderDisplay');
      buffer.writeln('- **Height**: ${profile.height.toStringAsFixed(1)} cm');
      buffer.writeln('- **Current Weight**: $weightDisplay kg\n');
      buffer.writeln('## 2. Activity Level and Energy Expenditure');
      buffer.writeln('- **Activity Level**: $activityDisplay');
      buffer.writeln('- **Estimated Daily Steps**: ${profile.estimatedSteps} steps/day');
      buffer.writeln('- **Basal Metabolic Rate (BMR - Mifflin-St Jeor)**: ${profile.bmr.toStringAsFixed(0)} kcal/day');
      buffer.writeln('- **Total Daily Energy Expenditure (TDEE)**: ${profile.tdee.toStringAsFixed(0)} kcal/day\n');
      buffer.writeln('## 3. Metabolic Goals and Objectives');
      buffer.writeln('- **Body Goal**: $goalDisplay');
      buffer.writeln('- **Daily Caloric Budget**: ${profile.targetCalories.toStringAsFixed(0)} kcal/day\n');
      buffer.writeln('## 4. Target Macronutrient Distribution');
      buffer.writeln('- **Protein**: ${profile.targetProtein.toStringAsFixed(0)} g/day (${(profile.targetProtein * 4.0).toStringAsFixed(0)} kcal)');
      buffer.writeln('- **Carbohydrates**: ${profile.targetCarbs.toStringAsFixed(0)} g/day (${(profile.targetCarbs * 4.0).toStringAsFixed(0)} kcal)');
      buffer.writeln('- **Fat**: ${profile.targetFat.toStringAsFixed(0)} g/day (${(profile.targetFat * 9.0).toStringAsFixed(0)} kcal)\n');
      buffer.writeln('## 5. Directives for the Diet Advisor');
      buffer.writeln('- **Protein Priority**: Evaluate longitudinal intake against daily protein requirements for the goal ($goalDisplay).');
      buffer.writeln('- **Fat & Sodium Balance**: Flag recurring patterns of excess saturated fat, cooking oils, or sodium relative to the daily budget.');
      buffer.writeln('- **Fiber & Carbohydrates**: Review fiber density, whole grains, and legumes against the target macronutrient split.');
      buffer.writeln('- **Goal Alignment**: Tailor visual hand menus and practical swaps towards ${_formatGoalShort(profile.bodyGoal, isEn: isEn)}.');
    } else {
      buffer.writeln('# Contexto Biológico y Metas Nutricionales del Comensal\n');
      buffer.writeln('## 1. Datos Biométricos');
      buffer.writeln('- **Nombre**: ${profile.name?.trim().isNotEmpty == true ? profile.name : 'Comensal'}');
      buffer.writeln('- **Edad**: ${profile.age} años');
      buffer.writeln('- **Género Biológico**: $genderDisplay');
      buffer.writeln('- **Estatura**: ${profile.height.toStringAsFixed(1)} cm');
      buffer.writeln('- **Peso Actual**: $weightDisplay kg\n');
      buffer.writeln('## 2. Nivel de Actividad y Gasto Energético');
      buffer.writeln('- **Nivel de Actividad**: $activityDisplay');
      buffer.writeln('- **Pasos Diarios Estimados**: ${profile.estimatedSteps} pasos/día');
      buffer.writeln('- **Tasa Metabólica Basal (TMB / BMR - Mifflin-St Jeor)**: ${profile.bmr.toStringAsFixed(0)} kcal/día');
      buffer.writeln('- **Gasto Energético Diario Total (TDEE)**: ${profile.tdee.toStringAsFixed(0)} kcal/día\n');
      buffer.writeln('## 3. Metas Metabólicas y Objetivos');
      buffer.writeln('- **Objetivo Corporal**: $goalDisplay');
      buffer.writeln('- **Presupuesto Calórico Diario**: ${profile.targetCalories.toStringAsFixed(0)} kcal/día\n');
      buffer.writeln('## 4. Distribución de Macronutrientes Objetivo');
      buffer.writeln('- **Proteínas**: ${profile.targetProtein.toStringAsFixed(0)} g/día (${(profile.targetProtein * 4.0).toStringAsFixed(0)} kcal)');
      buffer.writeln('- **Carbohidratos**: ${profile.targetCarbs.toStringAsFixed(0)} g/día (${(profile.targetCarbs * 4.0).toStringAsFixed(0)} kcal)');
      buffer.writeln('- **Grasas**: ${profile.targetFat.toStringAsFixed(0)} g/día (${(profile.targetFat * 9.0).toStringAsFixed(0)} kcal)\n');
      buffer.writeln('## 5. Directrices para el Asesor Nutricional (Diet Advisor)');
      buffer.writeln('- **Prioridad Proteica**: Evalúa en el historial semanal si el consumo promedio cubre los requerimientos del objetivo ($goalDisplay).');
      buffer.writeln('- **Equilibrio de Grasas y Sodio**: Identifica patrones recurrentes de exceso de grasa saturada, aceites de cocción o sodio respecto al presupuesto diario.');
      buffer.writeln('- **Fibra y Carbohidratos**: Revisa la densidad de fibra, cereales integrales y legumbres frente a la distribución objetivo de macronutrientes.');
      buffer.writeln('- **Alineación con el Objetivo**: Propón menús visuales y sustituciones prácticas orientadas a ${_formatGoalShort(profile.bodyGoal, isEn: isEn)}.');
    }

    return buffer.toString();
  }

  static String _formatActivityDisplay(String activityLevel, {bool isEn = false}) {
    switch (MetabolicCalculator.normalizeActivityLevel(activityLevel)) {
      case 'very_active':
        return isEn
            ? 'Very Active (intense exercise 6-7 days/week, 1.725x factor)'
            : 'Muy Activo (ejercicio intenso 6-7 días/semana, factor 1.725x)';
      case 'moderate':
        return isEn
            ? 'Moderate (moderate exercise 3-5 days/week, 1.55x factor)'
            : 'Moderado (ejercicio moderado 3-5 días/semana, factor 1.55x)';
      case 'light':
        return isEn
            ? 'Light (light exercise 1-3 days/week, 1.375x factor)'
            : 'Ligero (ejercicio ligero 1-3 días/semana, factor 1.375x)';
      case 'sedentary':
      default:
        return isEn
            ? 'Sedentary (little or no exercise, 1.2x factor)'
            : 'Sedentario (poco o ningún ejercicio, factor 1.2x)';
    }
  }

  static String _formatGoalDisplay(String bodyGoal, {bool isEn = false}) {
    switch (MetabolicCalculator.normalizeBodyGoal(bodyGoal)) {
      case 'fat_loss':
        return isEn
            ? 'Fat Loss (Caloric deficit of -500 kcal)'
            : 'Pérdida de Grasa (Déficit calórico de -500 kcal)';
      case 'muscle_gain':
        return isEn
            ? 'Muscle Gain (Caloric surplus of +300 kcal)'
            : 'Ganancia Muscular (Superávit calórico de +300 kcal)';
      case 'maintenance':
      default:
        return isEn
            ? 'Maintenance (TDEE Expenditure)'
            : 'Mantenimiento Normocalórico (Gasto TDEE)';
    }
  }

  static String _formatGoalShort(String bodyGoal, {bool isEn = false}) {
    switch (MetabolicCalculator.normalizeBodyGoal(bodyGoal)) {
      case 'fat_loss':
        return isEn ? 'controlled caloric deficit for fat loss' : 'déficit calórico controlado para pérdida de grasa';
      case 'muscle_gain':
        return isEn ? 'clean caloric surplus for hypertrophy' : 'superávit calórico limpio para hipertrofia';
      case 'maintenance':
      default:
        return isEn ? 'normocaloric maintenance and recomposition' : 'mantenimiento normocalórico y recomposición';
    }
  }
}
