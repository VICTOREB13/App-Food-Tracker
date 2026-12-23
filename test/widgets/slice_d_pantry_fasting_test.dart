import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/interfaces/fasting_dao_interface.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/features/fasting_tracker/fasting_tracker.dart';
import 'package:food_tracker/features/fasting_tracker/widgets/fasting_ticks_dial.dart';
import 'package:food_tracker/features/pantry_inventory/pantry_inventory.dart';
import 'package:food_tracker/features/pantry_inventory/widgets/pantry_item_tile.dart';

class _FakePantryDao implements IPantryDao {
  final List<PantryItem> items;
  final List<String> deletedIds = [];

  _FakePantryDao([List<PantryItem>? initial]) : items = List.of(initial ?? []);

  @override
  Future<int> insertPantryItem(PantryItem item) async {
    items.add(item);
    return 1;
  }

  @override
  Future<int> updatePantryItem(PantryItem item) async {
    final idx = items.indexWhere((i) => i.id == item.id);
    if (idx != -1) items[idx] = item;
    return 1;
  }

  @override
  Future<int> deletePantryItem(String id) async {
    deletedIds.add(id);
    items.removeWhere((i) => i.id == id);
    return 1;
  }

  @override
  Future<List<PantryItem>> getPantryItems({
    String? query,
    String? category,
    bool? onlyFavorites,
  }) async =>
      List.unmodifiable(items);

  @override
  Future<String> getPantryPromptContext() async => '';

  @override
  Future<Result<int, DatabaseFailure>> insertPantryItemResult(
    PantryItem item,
  ) async {
    await insertPantryItem(item);
    return const Success(1);
  }

  @override
  Future<Result<List<PantryItem>, DatabaseFailure>> getPantryItemsResult({
    String? query,
    String? category,
    bool? onlyFavorites,
  }) async =>
      Success(List.unmodifiable(items));
}

class _FakeFastingDao implements IFastingDao {
  FastingLog? activeLog;

  _FakeFastingDao([this.activeLog]);

  @override
  Future<int> insertFastingLog(FastingLog log) async {
    if (log.isActive) activeLog = log;
    return 1;
  }

  @override
  Future<int> updateFastingLog(FastingLog log) async {
    activeLog = log.isActive ? log : null;
    return 1;
  }

  @override
  Future<int> deleteFastingLog(String id) async {
    if (activeLog?.id == id) activeLog = null;
    return 1;
  }

  @override
  Future<FastingLog?> getActiveFastingLog() async => activeLog;

  @override
  Future<List<FastingLog>> getAllFastingLogs() async =>
      activeLog != null ? [activeLog!] : [];

  @override
  Future<FastingLog?> getFastingLogById(String id) async =>
      activeLog?.id == id ? activeLog : null;

  @override
  Future<List<FastingLog>> getRecentFastingLogs({int limit = 10}) async =>
      activeLog != null ? [activeLog!] : [];

  @override
  Future<Result<int, DatabaseFailure>> insertFastingLogResult(
    FastingLog log,
  ) async {
    await insertFastingLog(log);
    return const Success(1);
  }

  @override
  Future<Result<FastingLog?, DatabaseFailure>> getActiveFastingLogResult() async =>
      Success(activeLog);

  @override
  Future<Result<List<FastingLog>, DatabaseFailure>> getAllFastingLogsResult() async =>
      Success(activeLog != null ? [activeLog!] : []);
}

void main() {
  void setNarrowViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  group('Slice D - PantryInventoryView', () {
    testWidgets('shows delete confirmation dialog and cancels without deleting',
        (tester) async {
      setNarrowViewport(tester);
      final item = PantryItem(
        id: 'p1',
        name: 'Yogur Griego Natural Orgánico Extra Proteico',
        brand: 'Chobani',
        calories: 120,
        protein: 15,
        carbs: 5,
        fat: 2,
        servingSize: 150,
        packageWeight: 500,
        stockQuantity: 50,
        expirationDate: DateTime.now().subtract(const Duration(days: 1)),
      );
      final dao = _FakePantryDao([item]);
      final controller = PantryInventoryController(pantryDao: dao);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          themeAnimationDuration: Duration.zero,
          home: PantryInventoryView(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PantryItemTile), findsOneWidget);
      expect(tester.takeException(), isNull);

      final scanFab = tester.widget<FloatingActionButton>(
        find.byWidgetPredicate(
          (w) => w is FloatingActionButton && w.heroTag == 'fab_scan_label',
        ),
      );
      expect(scanFab.tooltip, isNotNull);
      expect(scanFab.tooltip, isNotEmpty);

      await tester.tap(find.byKey(const Key('delete_pantry_p1')));
      await tester.pumpAndSettle();

      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(of: dialog, matching: find.text(item.name)),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Cancelar')),
      );
      await tester.pumpAndSettle();

      expect(dao.deletedIds, isEmpty);
      expect(find.byType(PantryItemTile), findsOneWidget);

      await tester.tap(find.byKey(const Key('delete_pantry_p1')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(ElevatedButton, 'Eliminar'),
        ),
      );
      await tester.pumpAndSettle();

      expect(dao.deletedIds, equals(['p1']));
      expect(find.byKey(const Key('empty_pantry_scan_button')), findsOneWidget);
      expect(find.byKey(const Key('empty_pantry_add_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders long item badges cleanly in dark mode at 320 dp',
        (tester) async {
      setNarrowViewport(tester);
      final dao = _FakePantryDao([
        PantryItem(
          id: 'p2',
          name: 'Avena Integral Orgánica en Hojuelas Sin Gluten',
          brand: 'Quaker',
          calories: 380,
          protein: 13,
          carbs: 67,
          fat: 7,
          servingSize: 100,
          packageWeight: 500,
          stockQuantity: 80,
          expirationDate: DateTime.now().add(const Duration(days: 2)),
        ),
      ]);
      final controller = PantryInventoryController(pantryDao: dao);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          themeAnimationDuration: Duration.zero,
          home: PantryInventoryView(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PantryItemTile), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Slice D - FastingTrackerView', () {
    testWidgets('renders active state at 320 dp in light and dark themes with RepaintBoundary',
        (tester) async {
      setNarrowViewport(tester);

      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final dao = _FakeFastingDao(
          FastingLog(
            startTime: DateTime.now().subtract(const Duration(hours: 6)),
            targetHours: 16.0,
            isActive: true,
          ),
        );
        final controller = FastingTrackerController(fastingDao: dao);
        await controller.init();

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            themeAnimationDuration: Duration.zero,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: FastingTrackerView(controller: controller),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(VeCard), findsOneWidget);
        expect(find.byType(FastingTicksDial), findsOneWidget);
        expect(
          find.ancestor(
            of: find.byType(FastingTicksDial),
            matching: find.byType(RepaintBoundary),
          ),
          findsWidgets,
        );
        final semanticsWidget = tester.widget<Semantics>(
          find
              .ancestor(
                of: find.byType(FastingTicksDial),
                matching: find.byType(Semantics),
              )
              .first,
        );
        expect(semanticsWidget.properties.label, contains('Ayuno Intermitente'));
        expect(semanticsWidget.properties.label, contains('En curso'));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      }
    });
  });
}
