import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/pantry_dao.dart';
import 'package:food_tracker/core/services/ai/gemini_resilience_helper.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Pantry Prompt Context Tests', () {
    late Database db;
    late PantryDao pantryDao;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 6,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createPantryTable(d),
        ),
      );
      pantryDao = PantryDao(() async => db);
    });

    tearDown(() async {
      await db.close();
    });

    test('returns empty string when pantry is empty', () async {
      final context = await pantryDao.getPantryPromptContext();
      expect(context, isEmpty);
    });

    test('formats pantry items into compact prompt context string', () async {
      await pantryDao.insertPantryItem(PantryItem(
        id: 'p1',
        name: 'Harina PAN',
        brand: 'Empresas Polar',
        calories: 365,
        protein: 7,
        carbs: 78,
        fat: 1.5,
        servingSize: 100,
        servingUnit: 'g',
        matchKeywords: 'arepa, masa',
      ));

      await pantryDao.insertPantryItem(PantryItem(
        id: 'p2',
        name: 'Avena en Hojuelas',
        brand: 'Quaker',
        calories: 370,
        protein: 13,
        carbs: 66,
        fat: 7,
        servingSize: 100,
        servingUnit: 'g',
      ));

      final context = await pantryDao.getPantryPromptContext();

      expect(context, startsWith('Despensa del usuario: '));
      expect(context, contains('Empresas Polar - Harina PAN (365 kcal/100g, P: 7.0g, C: 78.0g, F: 1.5g | arepa, masa)'));
      expect(context, contains('Quaker - Avena en Hojuelas (370 kcal/100g, P: 13.0g, C: 66.0g, F: 7.0g)'));
    });

    test('GeminiResilienceHelper injects pantry context into system prompt without masterPrompt bias', () {
      const pantrySnippet = 'Despensa del usuario: Harina PAN (365 kcal/100g)';
      final systemPrompt = GeminiResilienceHelper.buildSystemPrompt(
        masterPrompt: 'Objetivo: Déficit calórico',
        pantryContext: pantrySnippet,
      );

      expect(systemPrompt, contains('--- DESPENSA Y MARCAS PERSONALES DEL COMENSAL ---'));
      expect(systemPrompt, contains(pantrySnippet));
      expect(systemPrompt, contains('utiliza prioritariamente los valores y proporciones de su despensa personal'));
      expect(systemPrompt, isNot(contains('Déficit calórico')));
    });

    test('GeminiVisionService builds system instruction with pantry context', () {
      const pantrySnippet = 'Despensa del usuario: Avena Quaker';
      final instruction = GeminiVisionService.buildSystemInstruction(
        null,
        pantrySnippet,
      );

      expect(instruction, contains('--- DESPENSA Y MARCAS PERSONALES DEL COMENSAL ---'));
      expect(instruction, contains(pantrySnippet));
    });

    test('caps empty-hint pantry prompt context at 10 items, prioritizes verified items, and includes micronutrients', () async {
      for (int i = 0; i < 45; i++) {
        await pantryDao.insertPantryItem(PantryItem(
          id: 'item_$i',
          name: 'Alimento $i',
          calories: 100 + i,
          protein: 5,
          carbs: 10,
          fat: 2,
          isVerifiedByUser: i == 0,
          fiber: i == 0 ? 4.5 : 0.0,
          sodium: i == 0 ? 120.0 : 0.0,
        ));
      }

      final context = await pantryDao.getPantryPromptContext();
      final entries = context.replaceFirst('Despensa del usuario: ', '').split('; ');
      expect(entries.length, equals(10));
      expect(entries.first, contains('Alimento 0'));
      expect(entries.first, contains('Fib: 4.5g'));
      expect(entries.first, contains('Na: 120mg'));
    });

    test('getRelevantPantryPromptContext delegates when hint is empty or null', () async {
      await pantryDao.insertPantryItem(PantryItem(
        id: 'p1',
        name: 'Avena',
        calories: 370,
        protein: 13,
        carbs: 66,
        fat: 7,
      ));
      final base = await pantryDao.getPantryPromptContext();
      expect(await pantryDao.getRelevantPantryPromptContext(), equals(base));
      expect(await pantryDao.getRelevantPantryPromptContext(contextHint: '  a  '), equals(base));
    });

    test('getRelevantPantryPromptContext promotes diacritic-insensitive matches into top 40', () async {
      for (int i = 0; i < 42; i++) {
        await pantryDao.insertPantryItem(PantryItem(
          id: 'verified_$i',
          name: 'Verificado $i',
          calories: 100 + i,
          protein: 5,
          carbs: 10,
          fat: 2,
          isVerifiedByUser: true,
        ));
      }
      await pantryDao.insertPantryItem(PantryItem(
        id: 'match_exact',
        name: 'Proteína de Arveja',
        brand: 'Orgánica',
        matchKeywords: 'batido atún',
        calories: 120,
        protein: 24,
        carbs: 2,
        fat: 1,
      ));
      await pantryDao.insertPantryItem(PantryItem(
        id: 'match_sub',
        name: 'Superproteina Mix',
        calories: 110,
        protein: 20,
        carbs: 3,
        fat: 1,
      ));

      final context = await pantryDao.getRelevantPantryPromptContext(
        contextHint: 'proteina con atun',
      );
      final entries = context.replaceFirst('Despensa del usuario: ', '').split('; ');
      expect(entries.length, equals(40));
      expect(entries[0], contains('Proteína de Arveja'));
      expect(entries[1], contains('Superproteina Mix'));
      expect(entries[2], contains('Verificado 0'));
    });
  });
}
