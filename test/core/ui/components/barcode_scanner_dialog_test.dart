import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/nutrition/ml_kit_service.dart';
import 'package:food_tracker/core/ui/components/barcode_scanner_dialog.dart';
import 'package:food_tracker/features/food_entry/services/barcode_lookup_service.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

class _FakeMlKitService extends Fake implements MlKitService {
  String? nextBarcode;
  int scanCalls = 0;

  @override
  Future<String?> scanBarcodeFromCamera() async {
    scanCalls++;
    return nextBarcode;
  }
}

class _FakeBarcodeLookup extends Fake implements BarcodeLookupService {
  final Map<String, PantryItem> catalog;
  final List<String> queried = [];

  _FakeBarcodeLookup(this.catalog);

  @override
  Future<PantryItem?> lookupBarcode(
    String rawBarcode, {
    String? usdaApiKeyOverride,
  }) async {
    queried.add(rawBarcode);
    return catalog[rawBarcode];
  }
}

void main() {
  tearDown(() {
    BarcodeLookupService.resetInstance();
  });

  group('BarcodeScannerDialog', () {
    testWidgets('happy path: camera scan fills code, looks up item, and returns it', (tester) async {
      final expected = PantryItem(
        id: 'b1',
        name: 'Avena Quaker',
        barcode: '7501055300075',
        calories: 370,
        protein: 13,
        carbs: 66,
        fat: 7,
      );
      final fakeMlKit = _FakeMlKitService()..nextBarcode = '7501055300075';
      final fakeLookup = _FakeBarcodeLookup({'7501055300075': expected});
      BarcodeLookupService.setMockInstance(fakeLookup);

      PantryItem? dialogResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  dialogResult = await showBarcodeScannerDialog(
                    context,
                    mlKitService: fakeMlKit,
                  );
                },
                child: const Text('Open Barcode'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Barcode'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('barcode_camera_scan_button')));
      await tester.pumpAndSettle();

      expect(fakeMlKit.scanCalls, equals(1));
      expect(fakeLookup.queried, equals(['7501055300075']));
      expect(dialogResult?.name, equals('Avena Quaker'));
    });

    testWidgets('edge: cancelled camera keeps dialog open for manual fallback', (tester) async {
      final manualItem = PantryItem(
        id: 'b2',
        name: 'Yogurt Griego',
        barcode: '1234567890123',
        calories: 120,
        protein: 15,
        carbs: 6,
        fat: 4,
      );
      final fakeMlKit = _FakeMlKitService()..nextBarcode = null;
      final fakeLookup = _FakeBarcodeLookup({'1234567890123': manualItem});
      BarcodeLookupService.setMockInstance(fakeLookup);

      PantryItem? dialogResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  dialogResult = await showBarcodeScannerDialog(
                    context,
                    mlKitService: fakeMlKit,
                  );
                },
                child: const Text('Open Barcode'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Barcode'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('barcode_camera_scan_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('barcode_camera_scan_button')), findsOneWidget);

      await tester.enterText(find.byType(TextField), '1234567890123');
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      expect(dialogResult?.name, equals('Yogurt Griego'));
    });

    testWidgets('boundary: unknown manual barcode displays not-found message', (tester) async {
      BarcodeLookupService.setMockInstance(_FakeBarcodeLookup(const {}));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showBarcodeScannerDialog(
                  context,
                  mlKitService: _FakeMlKitService(),
                ),
                child: const Text('Open Barcode'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Barcode'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '0000000000000');
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('barcode_camera_scan_button')), findsOneWidget);
      expect(find.textContaining('no encontrado'), findsOneWidget);
    });
  });
}
