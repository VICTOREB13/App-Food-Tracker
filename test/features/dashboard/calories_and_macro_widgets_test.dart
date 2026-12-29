import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/dashboard/widgets/calories_hero_ring.dart';
import 'package:food_tracker/features/dashboard/widgets/macro_bento_card.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('CaloriesHeroRing and MacroBentoCard Widget Tests', () {
    testWidgets('CaloriesHeroRing displays percentage and flame icon', (tester) async {
      await tester.pumpWidget(_wrap(const CaloriesHeroRing(current: 1500, goal: 2000)));
      expect(find.text('🔥'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('CaloriesHeroRing handles zero goal edge case cleanly', (tester) async {
      await tester.pumpWidget(_wrap(const CaloriesHeroRing(current: 0, goal: 0)));
      expect(find.text('0%'), findsOneWidget);
    });

    testWidgets('MacroBentoCard displays label, emoji, metrics and progress', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MacroBentoCard(
            label: 'Proteína',
            iconEmoji: '🍗',
            current: 120,
            goal: 150,
            color: Colors.red,
          ),
        ),
      );
      expect(find.text('Proteína'), findsOneWidget);
      expect(find.text('🍗'), findsOneWidget);
      expect(find.text('120/150g'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });
  });
}
