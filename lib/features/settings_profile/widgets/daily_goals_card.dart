import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/utils/number_parser.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

class DailyGoalsCard extends StatefulWidget {
  final DailyGoals initialGoals;
  final ValueChanged<DailyGoals> onSaveGoals;
  final bool embedded;

  const DailyGoalsCard({
    super.key,
    required this.initialGoals,
    required this.onSaveGoals,
    this.embedded = false,
  });

  @override
  State<DailyGoalsCard> createState() => _DailyGoalsCardState();
}

class _DailyGoalsCardState extends State<DailyGoalsCard> {
  late final TextEditingController _caloriesController;
  late final TextEditingController _proteinController;
  late final TextEditingController _carbsController;
  late final TextEditingController _fatController;

  @override
  void initState() {
    super.initState();
    _initControllers(widget.initialGoals);
  }

  @override
  void didUpdateWidget(covariant DailyGoalsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialGoals != widget.initialGoals) {
      _updateControllers(widget.initialGoals);
    }
  }

  void _initControllers(DailyGoals goals) {
    _caloriesController = TextEditingController(text: goals.calories.toStringAsFixed(0));
    _proteinController = TextEditingController(text: goals.protein.toStringAsFixed(0));
    _carbsController = TextEditingController(text: goals.carbs.toStringAsFixed(0));
    _fatController = TextEditingController(text: goals.fat.toStringAsFixed(0));
  }

  void _updateControllers(DailyGoals goals) {
    _caloriesController.text = goals.calories.toStringAsFixed(0);
    _proteinController.text = goals.protein.toStringAsFixed(0);
    _carbsController.text = goals.carbs.toStringAsFixed(0);
    _fatController.text = goals.fat.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    super.dispose();
  }

  void _onSave() {
    final cal = parseLocalizedDouble(_caloriesController.text) ?? 2000.0;
    final prot = parseLocalizedDouble(_proteinController.text) ?? 140.0;
    final carbs = parseLocalizedDouble(_carbsController.text) ?? 220.0;
    final fat = parseLocalizedDouble(_fatController.text) ?? 65.0;

    final updated = DailyGoals(
      calories: cal,
      protein: prot,
      carbs: carbs,
      fat: fat,
    );
    widget.onSaveGoals(updated);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final numStyle = AppTypography.numeric(fontSize: 14, color: AppColors.textPrimary(context));
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.track_changes_outlined, size: 20, color: AppColors.textForAccent(context, AppColors.protein)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.dailyGoalsHeader,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: AppColors.textSecondary(context),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _caloriesController,
                style: numStyle,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.calories, suffixText: 'kcal'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _proteinController,
                style: numStyle,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.protein, suffixText: 'g'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _carbsController,
                style: numStyle,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.carbs, suffixText: 'g'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _fatController,
                style: numStyle,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.fat, suffixText: 'g'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton.icon(
            onPressed: _onSave,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.surfaceSubtle(context),
              foregroundColor: AppColors.textPrimary(context),
              elevation: 0,
              minimumSize: const Size(48, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: AppColors.border(context)),
              ),
            ),
            icon: const Icon(Icons.save_outlined, size: 16),
            label: Text(l10n.updateGoalsAction, style: AppTypography.body(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
    return widget.embedded ? Padding(padding: const EdgeInsets.all(16), child: content) : VeCard(child: content);
  }
}
