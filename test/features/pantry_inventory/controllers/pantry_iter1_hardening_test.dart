import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/features/pantry_inventory/pantry_inventory.dart';

class _StaleAwarePantryDao implements IPantryDao {
  final List<PantryItem> items = [];
  int insertCalls = 0;
  int updateCalls = 0;
  bool simulateExternalDeleteOnUpdate = false;

  @override
  Future<int> insertPantryItem(PantryItem item) async {
    insertCalls++;
    items.removeWhere((i) => i.id == item.id);
    items.add(item);
    return 1;
  }

  @override
  Future<int> updatePantryItem(PantryItem item) async {
    updateCalls++;
    if (simulateExternalDeleteOnUpdate) {
      items.removeWhere((i) => i.id == item.id);
      return 0;
    }
    final idx = items.indexWhere((i) => i.id == item.id);
    if (idx == -1) return 0;
    items[idx] = item;
    return 1;
  }

  @override
  Future<int> deletePantryItem(String id) async {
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
  Future<Result<int, DatabaseFailure>> insertPantryItemResult(PantryItem item) async {
    await insertPantryItem(item);
    return const Result.ok(1);
  }

  @override
  Future<Result<List<PantryItem>, DatabaseFailure>> getPantryItemsResult({
    String? query,
    String? category,
    bool? onlyFavorites,
  }) async =>
      Result.ok(List.unmodifiable(items));
}

void main() {
  group('PantryItem & PantryInventoryState Hardening', () {
    test('fromSqliteMap supports stockQuantity up to 100000.0', () {
      final large = PantryItem.fromSqliteMap({
        'id': 'p-10k',
        'name': 'Arroz saco',
        'calories': 360,
        'protein': 7,
        'carbs': 80,
        'fat': 1,
        'stock_quantity': 10000,
      });
      final overMax = PantryItem.fromSqliteMap({
        'id': 'p-over',
        'name': 'Exceso',
        'calories': 100,
        'stock_quantity': 150000,
      });
      final negative = PantryItem.fromSqliteMap({
        'id': 'p-neg',
        'name': 'Negativo',
        'calories': 100,
        'stock_quantity': -5,
      });

      expect(large.stockQuantity, equals(10000.0));
      expect(overMax.stockQuantity, equals(100000.0));
      expect(negative.stockQuantity, equals(0.0));
    });

    test('isExpiringSoon computes UTC calendar day delta safely', () {
      final now = DateTime.now();
      PantryItem withOffset(int days) => PantryItem(
            name: 'Item',
            expirationDate: DateTime(now.year, now.month, now.day + days, 23, 59),
          );

      expect(withOffset(0).isExpiringSoon, isTrue);
      expect(withOffset(7).isExpiringSoon, isTrue);
      expect(withOffset(8).isExpiringSoon, isFalse);
      expect(withOffset(-1).isExpiringSoon, isFalse);
      expect(PantryItem(name: 'Sin fecha').isExpiringSoon, isFalse);
    });

    test('filteredItems performs accent-free matching and handles blank queries', () {
      final tuna = PantryItem(name: 'Atún en agua', brand: 'Dolorés', matchKeywords: 'proteína, omega');
      final milk = PantryItem(name: 'Leche entera', brand: 'Alpina');
      final state = PantryInventoryState(items: [tuna, milk]);

      expect(state.copyWith(searchQuery: 'atun').filteredItems.map((i) => i.name), equals(['Atún en agua']));
      expect(state.copyWith(searchQuery: 'dolores').filteredItems.map((i) => i.name), equals(['Atún en agua']));
      expect(state.copyWith(searchQuery: 'proteina').filteredItems.map((i) => i.name), equals(['Atún en agua']));
      expect(state.copyWith(searchQuery: '   ').filteredItems, hasLength(2));
      expect(state.copyWith(searchQuery: '\u0301').filteredItems, isEmpty);
    });
  });

  group('PantryInventoryController Hardening', () {
    late _StaleAwarePantryDao dao;
    late PantryInventoryController controller;

    setUp(() {
      dao = _StaleAwarePantryDao();
      controller = PantryInventoryController(pantryDao: dao);
    });

    tearDown(() {
      controller.dispose();
    });

    test('detectBrand enforces word boundaries and never matches short substrings of brand', () async {
      await controller.saveItem(PantryItem(id: 'b1', name: 'Yogurt', brand: 'Danone'));
      await controller.saveItem(PantryItem(id: 'b2', name: 'Leche', brand: 'Lala'));
      await controller.saveItem(PantryItem(id: 'b3', name: 'Queso', brand: 'La'));

      expect(controller.detectBrand('a'), isNull);
      expect(controller.detectBrand('la')?.id, equals('b3'));
      expect(controller.detectBrand('lala')?.id, equals('b2'));
      expect(controller.detectBrand('Compré Danone natural')?.id, equals('b1'));
      expect(controller.detectBrand('danon'), isNull);
    });

    test('saveItem and updateStock reinsert when update affects 0 rows', () async {
      final item = PantryItem(id: 'stale-1', name: 'Avena', stockQuantity: 500.0);
      await controller.saveItem(item);
      expect(dao.insertCalls, equals(1));

      dao.simulateExternalDeleteOnUpdate = true;
      await controller.saveItem(item.copyWith(name: 'Avena Editada'));
      expect(dao.updateCalls, equals(1));
      expect(dao.insertCalls, equals(2));
      expect(dao.items.single.name, equals('Avena Editada'));

      await controller.updateStock('stale-1', 250.0);
      expect(dao.updateCalls, equals(2));
      expect(dao.insertCalls, equals(3));
      expect(dao.items.single.stockQuantity, equals(250.0));
    });
  });
}
