import 'package:alchemist/alchemist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/macro_indicator_chip.dart';
import 'package:material_ui/material_ui.dart';

Widget _buildChipRow({required bool isCompact}) {
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      MacroIndicatorChip(
        label: 'P',
        value: '140g',
        accentColor: AppColors.protein,
        isCompact: isCompact,
      ),
      MacroIndicatorChip(
        label: 'C',
        value: '220g',
        accentColor: AppColors.carbs,
        isCompact: isCompact,
      ),
      MacroIndicatorChip(
        label: 'F',
        value: '65g',
        accentColor: AppColors.fat,
        isCompact: isCompact,
      ),
    ],
  );
}

void main() {
  group('MacroIndicatorChip Golden Tests', () {
    goldenTest(
      'renders standard and compact chips across light and dark themes',
      fileName: 'macro_indicator_chip',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 420),
        children: [
          GoldenTestScenario(
            name: 'light standard',
            child: Theme(
              data: AppTheme.lightTheme,
              child: ColoredBox(
                color: AppTheme.lightTheme.scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _buildChipRow(isCompact: false),
                ),
              ),
            ),
          ),
          GoldenTestScenario(
            name: 'light compact',
            child: Theme(
              data: AppTheme.lightTheme,
              child: ColoredBox(
                color: AppTheme.lightTheme.scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _buildChipRow(isCompact: true),
                ),
              ),
            ),
          ),
          GoldenTestScenario(
            name: 'dark standard',
            child: Theme(
              data: AppTheme.darkTheme,
              child: ColoredBox(
                color: AppTheme.darkTheme.scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _buildChipRow(isCompact: false),
                ),
              ),
            ),
          ),
          GoldenTestScenario(
            name: 'dark compact',
            child: Theme(
              data: AppTheme.darkTheme,
              child: ColoredBox(
                color: AppTheme.darkTheme.scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _buildChipRow(isCompact: true),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  });
}
