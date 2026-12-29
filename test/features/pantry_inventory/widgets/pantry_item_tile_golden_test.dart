import 'package:alchemist/alchemist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/domain/pantry_item.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/pantry_inventory/widgets/pantry_item_tile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap({required ThemeData theme, required Widget child}) {
  return Localizations(
    locale: const Locale('en'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Theme(
      data: theme,
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: Padding(padding: const EdgeInsets.all(12), child: child),
        ),
      ),
    ),
  );
}

void main() {
  final item = PantryItem(
    id: 'p-1',
    name: 'Greek Yogurt Plain',
    brand: 'Chobani',
    category: 'Dairy',
    calories: 100,
    protein: 17,
    carbs: 6,
    fat: 0.7,
    servingSize: 170,
    servingUnit: 'g',
    stockQuantity: 4,
    isVerifiedByUser: true,
    isFavorite: true,
  );

  group('PantryItemTile Golden Tests', () {
    goldenTest(
      'renders cleanly in light/dark themes at 320dp and 360dp',
      fileName: 'pantry_item_tile',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 384),
        children: [
          GoldenTestScenario(name: 'light 360', child: _wrap(theme: AppTheme.lightTheme, child: SizedBox(width: 360, child: PantryItemTile(item: item, onTap: () {}, onConsume: () {}, onDelete: () {})))),
          GoldenTestScenario(name: 'dark 360', child: _wrap(theme: AppTheme.darkTheme, child: SizedBox(width: 360, child: PantryItemTile(item: item, onTap: () {}, onConsume: () {}, onDelete: () {})))),
          GoldenTestScenario(name: 'light 320', child: _wrap(theme: AppTheme.lightTheme, child: SizedBox(width: 320, child: PantryItemTile(item: item, onTap: () {}, onConsume: () {}, onDelete: () {})))),
          GoldenTestScenario(name: 'dark 320', child: _wrap(theme: AppTheme.darkTheme, child: SizedBox(width: 320, child: PantryItemTile(item: item, onTap: () {}, onConsume: () {}, onDelete: () {})))),
        ],
      ),
    );
  });
}
