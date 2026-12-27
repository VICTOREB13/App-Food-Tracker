import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/services/export/clinical_excel_export_service.dart';
import 'package:food_tracker/core/services/export/clinical_pdf_export_service.dart';
import 'package:food_tracker/core/services/export/clinical_share_service.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';

class _PdfFakeDatabaseService implements IDatabaseService {
  final List<Meal> meals;
  _PdfFakeDatabaseService([this.meals = const []]);

  @override
  Future<List<Meal>> getMealsByRange(DateTime start, DateTime end) async => meals;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ClinicalPdfExportService Tests', () {
    late ClinicalPdfExportService service;
    late Meal meal1;

    setUp(() {
      meal1 = Meal(
        id: 'm1',
        name: 'Pollo con arroz y ensalada',
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 8, 13, 0),
        calories: 620,
        protein: 48,
        carbs: 65,
        fat: 16,
        fiber: 7,
        sodium: 420,
        sugar: 3,
        items: [
          FoodItem(name: 'Pechuga de pollo', estimatedGrams: 150, calories: 240, protein: 42, carbs: 0, fat: 5),
          FoodItem(name: 'Arroz blanco', estimatedGrams: 180, calories: 230, protein: 4, carbs: 50, fat: 1),
        ],
      );
      service = ClinicalPdfExportService(databaseService: _PdfFakeDatabaseService([meal1]));
    });

    test('generateClinicalPdf produces non-empty valid PDF bytes with %PDF magic header', () async {
      final pdfBytes = await service.generateClinicalPdf(meals: [meal1]);

      expect(pdfBytes.isNotEmpty, isTrue);
      // Valid PDF documents start with %PDF- (ASCII bytes: 0x25, 0x50, 0x44, 0x46, 0x2D)
      expect(pdfBytes.length, greaterThan(100));
      final header = String.fromCharCodes(pdfBytes.sublist(0, 5));
      expect(header, equals('%PDF-'));
    });

    test('generateClinicalPdf handles empty meal list cleanly without crashing', () async {
      final pdfBytes = await service.generateClinicalPdf(meals: []);
      expect(pdfBytes.isNotEmpty, isTrue);
      final header = String.fromCharCodes(pdfBytes.sublist(0, 5));
      expect(header, equals('%PDF-'));
    });

    test('exportClinicalPdfFile writes PDF file to specified directory', () async {
      final tempDir = await Directory.systemTemp.createTemp('pdf_test_');
      try {
        final now = DateTime.now();
        final file = await service.exportClinicalPdfFile(
          startDate: now.subtract(const Duration(days: 7)),
          endDate: now,
          targetDirectoryPath: tempDir.path,
        );

        expect(await file.exists(), isTrue);
        expect(file.path.endsWith('.pdf'), isTrue);
        final bytes = await file.readAsBytes();
        expect(bytes.length, greaterThan(100));
      } finally {
        await tempDir.delete(recursive: true);
      }
    });

    test('sanitizePdfText strips emojis, control chars, and normalizes smart punctuation', () async {
      expect(
        ClinicalPdfExportService.sanitizePdfText('Pollo 🍗 con “arroz” — delicioso…\t\n• \u200BOK'),
        equals('Pollo con "arroz" - delicioso... * OK'),
      );
      expect(
        ClinicalPdfExportService.sanitizePdfText('Café con leche\u00A0‘tibia’ – 100%'),
        equals("Café con leche 'tibia' - 100%"),
      );
      expect(ClinicalPdfExportService.sanitizePdfText(''), equals(''));

      final emojiMeal = Meal(
        id: 'm_emoji',
        name: 'Tacos 🌮 “al pastor” — picantes…',
        mealType: 'Cena 🌙',
        date: DateTime(2026, 10, 8, 20, 0),
        calories: 520,
        protein: 32,
        carbs: 48,
        fat: 20,
      );
      final pdfBytes = await service.generateClinicalPdf(meals: [emojiMeal]);
      expect(String.fromCharCodes(pdfBytes.sublist(0, 5)), equals('%PDF-'));
      expect(pdfBytes.length, greaterThan(100));
    });
  });

  group('ClinicalExcelExportService CSV Generation Tests', () {
    late ClinicalExcelExportService service;

    setUp(() {
      service = ClinicalExcelExportService();
    });

    test('generates CSV with UTF-8 BOM and correct clinical header', () {
      final csv = service.generateClinicalCsv(meals: []);

      expect(csv.startsWith('\uFEFF'), isTrue, reason: 'Must contain UTF-8 BOM for Excel compatibility');
      expect(csv, contains('Fecha,Hora,Tipo de Comida,Nombre del Plato,Calorías (kcal),Proteína (g),Carbohidratos (g),Grasas (g),Fibra (g),Sodio (mg),Azúcar (g),Ingredientes Desglosados,Notas'));
      expect(csv, contains('--- RESUMEN CLÍNICO ACUMULADO ---'));
      expect(csv, contains('TOTAL ACUMULADO'));
      expect(csv, contains('PROMEDIO DIARIO'));
    });

    test('escapes fields properly per RFC 4180', () {
      expect(ClinicalExcelExportService.escapeCsvField('Arroz blanco'), 'Arroz blanco');
      expect(ClinicalExcelExportService.escapeCsvField('Arroz, frijoles'), '"Arroz, frijoles"');
      expect(ClinicalExcelExportService.escapeCsvField('Pollo "asado"'), '"Pollo ""asado"""');
      expect(ClinicalExcelExportService.escapeCsvField('Línea 1\nLínea 2'), '"Línea 1\nLínea 2"');
    });

    test('neutralizes CWE-1236 CSV formula injection payloads', () {
      expect(ClinicalExcelExportService.escapeCsvField('=1+1'), "'=1+1");
      expect(ClinicalExcelExportService.escapeCsvField('+cmd|calc'), "'+cmd|calc");
      expect(ClinicalExcelExportService.escapeCsvField('-2+3'), "'-2+3");
      expect(ClinicalExcelExportService.escapeCsvField('@SUM(1+1)'), "'@SUM(1+1)");
      expect(ClinicalExcelExportService.escapeCsvField('\t=1+1'), "'\t=1+1");
      expect(ClinicalExcelExportService.escapeCsvField('  =HYPERLINK("x")'), '"\'  =HYPERLINK(""x"")"');
      expect(ClinicalExcelExportService.escapeCsvField('=cmd,"arg"'), '"\'=cmd,""arg"""');
    });

    test('formats clinical meal rows, items breakdown, and cumulative totals correctly', () {
      final meal1 = Meal(
        id: 'm1',
        name: 'Pabellón Criollo, Especial',
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4, 13, 30),
        calories: 750,
        protein: 42,
        carbs: 85,
        fat: 22,
        fiber: 12,
        sodium: 480,
        sugar: 6,
        notes: 'Sin queso rallado adicional',
        items: [
          FoodItem(name: 'Carne mechada', estimatedGrams: 120, calories: 250, protein: 28, carbs: 2, fat: 14),
          FoodItem(name: 'Caraotas negras', estimatedGrams: 140, calories: 180, protein: 10, carbs: 30, fat: 1, fiber: 9),
          FoodItem(name: 'Arroz blanco', estimatedGrams: 150, calories: 200, protein: 4, carbs: 45, fat: 1),
          FoodItem(name: 'Tajadas de plátano', estimatedGrams: 60, calories: 120, protein: 0, carbs: 8, fat: 6, sugar: 5),
        ],
      );

      final meal2 = Meal(
        id: 'm2',
        name: 'Cena Ligera',
        mealType: 'Cena',
        date: DateTime(2026, 10, 4, 20, 0),
        calories: 350,
        protein: 25,
        carbs: 15,
        fat: 10,
        fiber: 4,
        sodium: 220,
        sugar: 2,
        notes: null,
        items: [
          FoodItem(name: 'Ensalada con atún', estimatedGrams: 180, calories: 350, protein: 25, carbs: 15, fat: 10),
        ],
      );

      final csv = service.generateClinicalCsv(meals: [meal1, meal2]);

      // Meal 1 row check (escaped due to comma in name)
      expect(csv, contains('"Pabellón Criollo, Especial"'));
      expect(csv, contains('Almuerzo'));
      expect(csv, contains('750.0'));
      expect(csv, contains('42.0'));
      expect(csv, contains('480.0'));
      expect(csv, contains('Carne mechada (120g - 250 kcal)'));
      expect(csv, contains('Sin queso rallado adicional'));

      // Meal 2 row check
      expect(csv, contains('Cena Ligera'));
      expect(csv, contains('350.0'));
      expect(csv, contains('25.0'));

      // Cumulative summary check: total cal = 1100, prot = 67, sodium = 700
      expect(csv, contains('1100.0'));
      expect(csv, contains('67.0'));
      expect(csv, contains('700.0'));
      expect(csv, contains('2 comidas registradas'));
      expect(csv, contains('1 días analizados'));
    });
  });

  group('ClinicalShareService Tests', () {
    late ClinicalShareService service;

    setUp(() {
      service = ClinicalShareService.instance;
    });

    test('ClinicalShareService provides singleton instance', () {
      expect(service, isNotNull);
    });

    test('resolveMimeType maps standard extensions accurately', () {
      expect(service.resolveMimeType('clinical_report.pdf'), equals('application/pdf'));
      expect(service.resolveMimeType('/path/to/data.csv'), equals('text/csv'));
      expect(service.resolveMimeType('backup.json'), equals('application/json'));
      expect(service.resolveMimeType('photo.png'), equals('image/png'));
      expect(service.resolveMimeType('picture.jpg'), equals('image/jpeg'));
      expect(service.resolveMimeType('picture.jpeg'), equals('image/jpeg'));
      expect(service.resolveMimeType('unknown.xyz'), equals('application/octet-stream'));
      expect(service.resolveMimeType('UPPERCASE.PDF'), equals('application/pdf'));
    });

    test('shareFile returns false if file does not exist', () async {
      final nonExistent = File('path/that/does/not/exist_test_123.pdf');
      final result = await service.shareFile(nonExistent);
      expect(result, isFalse);
    });

    test('openFile returns false if file does not exist', () async {
      final nonExistent = File('path/that/does/not/exist_test_123.csv');
      final result = await service.openFile(nonExistent);
      expect(result, isFalse);
    });

    test('launchWindowsFallback avoids cmd.exe and rejects control characters', () async {
      String? capturedExe;
      List<String>? capturedArgs;
      service.setProcessRunnerForTesting((exe, args) async {
        capturedExe = exe;
        capturedArgs = args;
        return ProcessResult(1, 0, '', '');
      });
      addTearDown(() => service.setProcessRunnerForTesting(null));

      final injectedPath = r'C:\tmp\report & calc.exe.csv';
      final ok = await service.launchWindowsFallback(injectedPath);
      expect(ok, isTrue);
      expect(capturedExe, equals('rundll32.exe'));
      expect(capturedExe, isNot(equals('cmd')));
      expect(capturedArgs, isNotNull);
      expect(capturedArgs!.first, equals('url.dll,FileProtocolHandler'));
      expect(capturedArgs!.length, equals(2));
      expect(capturedArgs![1], contains('report & calc.exe.csv'));

      capturedExe = null;
      expect(await service.launchWindowsFallback('   '), isFalse);
      expect(await service.launchWindowsFallback('report\r\ncalc.csv'), isFalse);
      expect(await service.launchWindowsFallback('report\x00.csv'), isFalse);
      expect(capturedExe, isNull);
    });
  });
}
