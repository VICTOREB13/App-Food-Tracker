import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_connection_factory.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/pantry_dao.dart';
import 'package:food_tracker/core/database/daos/pantry_fts5_helper.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

Future<Database> _openFreshV8() async {
  return databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 8,
      singleInstance: false,
      onConfigure: DatabaseConnectionFactory.configurePragmas,
      onCreate: (db, _) => DatabaseSchema.createAllTables(db),
      onUpgrade: DatabaseSchema.onUpgrade,
      onOpen: (db) => PantryFts5Helper.ensureFts5Once(db),
    ),
  );
}

Future<Database> _openPreFtsV8() async {
  return databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 8,
      singleInstance: false,
      onConfigure: DatabaseConnectionFactory.configurePragmas,
      onCreate: (db, _) async {
        await DatabaseSchema.createPantryTable(db);
      },
    ),
  );
}

Future<void> _seedBenchmarkRows(Database db, int count) async {
  const bases = [
    ('Arepa Reina Pepiada', 'Casa Latina', 'desayuno maiz pollo aguacate'),
    ('Café Molido Espresso', 'Juan Valdez', 'bebida tostado aroma'),
    ('Atún en Agua', 'Van Camps', 'pescado proteina lata'),
    ('Plátano Maduro', 'Fresco Campo', 'fruta carbohidrato potasio'),
    ('Avena Integral', 'Quaker', 'cereal fibra desayuno'),
    ('Pechuga de Pollo', 'Avícola Nacional', 'carne magra proteina'),
    ('Lentejas Pardinas', 'El Grano', 'legumbre hierro vegetal'),
    ('Yogur Griego Natural', 'Alpina', 'lacteo probiotico proteina'),
    ('Arroz Basmati', 'Diana', 'grano acompanamiento blanco'),
    ('Quinoa Blanca Orgánica', 'Andina', 'pseudocereal proteina sin gluten'),
  ];
  await db.transaction((txn) async {
    final batch = txn.batch();
    for (var i = 0; i < count; i++) {
      final (name, brand, keywords) = bases[i % bases.length];
      final suffix = i.toString().padLeft(4, '0');
      final item = PantryItem(
        id: 'bench-$i',
        name: '$name #$suffix',
        brand: '$brand $i',
        category: i % 3 == 0 ? 'Desayuno' : 'Almuerzo',
        calories: 100 + (i % 300).toDouble(),
        protein: 5 + (i % 25).toDouble(),
        carbs: 10 + (i % 40).toDouble(),
        fat: 1 + (i % 15).toDouble(),
        matchKeywords: '$keywords lote$suffix',
        isFavorite: i % 50 == 0,
      );
      final map = Map<String, dynamic>.from(item.toSqliteMap());
      map['search_text'] =
          '${name.toLowerCase()} ${brand.toLowerCase()} $keywords lote$suffix #$suffix'
              .replaceAll('é', 'e')
              .replaceAll('ú', 'u')
              .replaceAll('á', 'a')
              .replaceAll('í', 'i')
              .replaceAll('ó', 'o');
      batch.insert('pantry_items', map, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  });
}

Future<({double avgUs, double totalMs})> _measureSearchLatency(
  PantryDao dao,
  List<String> queries,
  int rounds,
) async {
  // Warm up before measuring.
  for (final q in queries) {
    await dao.getPantryItems(query: q);
  }
  final sw = Stopwatch()..start();
  for (var r = 0; r < rounds; r++) {
    for (final q in queries) {
      await dao.getPantryItems(query: q);
    }
  }
  sw.stop();
  final totalQueries = queries.length * rounds;
  return (
    avgUs: sw.elapsedMicroseconds / totalQueries,
    totalMs: sw.elapsedMicroseconds / 1000.0,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('PantryFts5Helper Query Sanitization', () {
    test('strips diacritics, FTS5 syntax chars, and reserved boolean operators', () {
      expect(PantryFts5Helper.buildPrefixMatchQuery(''), isEmpty);
      expect(PantryFts5Helper.buildPrefixMatchQuery('   \u0301  '), isEmpty);
      expect(PantryFts5Helper.buildPrefixMatchQuery('café'), equals('"cafe"*'));
      expect(PantryFts5Helper.buildPrefixMatchQuery('Atún'), equals('"atun"*'));
      expect(PantryFts5Helper.buildPrefixMatchQuery('Plátano'), equals('"platano"*'));
      expect(PantryFts5Helper.buildPrefixMatchQuery('Arepa Reina'), equals('"arepa"* "reina"*'));
      expect(PantryFts5Helper.buildPrefixMatchQuery('*"OR 1=1--'), equals('"1"*'));
      expect(PantryFts5Helper.buildPrefixMatchQuery('NEAR/3'), equals('"3"*'));
      expect(PantryFts5Helper.buildPrefixMatchQuery('foo:bar'), equals('"foo"* "bar"*'));
      expect(
        PantryFts5Helper.buildPrefixMatchQuery('("café"^2 + -atún* OR NOT AND NEAR)'),
        equals('"cafe"* "2"* "atun"*'),
      );
      expect(PantryFts5Helper.buildPrefixMatchQuery('OR AND NOT NEAR'), isEmpty);
      expect(PantryFts5Helper.buildPrefixMatchQuery('***"^()+-:'), isEmpty);
    });
  });

  group('SQLite FTS5 Capability, Matching & Trigger Sync', () {
    test('reports host FFI SQLite version & FTS5 support and matches diacritics/prefixes safely', () async {
      final db = await _openFreshV8();
      addTearDown(db.close);

      final versionRows = await db.rawQuery('SELECT sqlite_version() AS version;');
      final compileRows = await db.rawQuery('PRAGMA compile_options;');
      final hasFts5Option = compileRows.any(
        (r) => r.values.first?.toString().toUpperCase().contains('FTS5') ?? false,
      );
      final available = await PantryFts5Helper.isAvailable(db);
      final version = versionRows.first['version'];
      debugPrint(
        '[FTS5 Probe] SQLite=$version compile_option_ENABLE_FTS5=$hasFts5Option runtime_available=$available',
      );
      expect(available, isTrue);

      final dao = PantryDao(() async => db);
      await dao.insertPantryItem(PantryItem(
        id: 'i1',
        name: 'Arepa Reina Pepiada',
        brand: 'Casa Caracas',
        category: 'Desayuno',
        matchKeywords: 'maíz aguacate pollo',
        calories: 310,
        isFavorite: true,
      ));
      await dao.insertPantryItem(PantryItem(
        id: 'i2',
        name: 'Café Molido Premium',
        brand: 'Juan Valdez',
        category: 'Bebidas',
        matchKeywords: 'tostado espresso',
        calories: 5,
      ));
      await dao.insertPantryItem(PantryItem(
        id: 'i3',
        name: 'Atún en Agua',
        brand: 'Van Camps',
        category: 'Proteína',
        matchKeywords: 'pescado omega',
        calories: 116,
      ));
      await dao.insertPantryItem(PantryItem(
        id: 'i4',
        name: 'Plátano Maduro',
        brand: 'Huerta Ñame',
        category: 'Frutas',
        matchKeywords: 'carbohidrato dulce',
        calories: 122,
      ));

      expect((await dao.getPantryItems(query: 'arep')).map((e) => e.id), equals(['i1']));
      expect((await dao.getPantryItems(query: 'arep rein')).map((e) => e.id), equals(['i1']));
      expect((await dao.getPantryItems(query: 'café')).map((e) => e.id), equals(['i2']));
      expect((await dao.getPantryItems(query: 'cafe')).map((e) => e.id), equals(['i2']));
      expect((await dao.getPantryItems(query: 'atun')).map((e) => e.id), equals(['i3']));
      expect((await dao.getPantryItems(query: 'platano')).map((e) => e.id), equals(['i4']));
      expect((await dao.getPantryItems(query: 'name')).map((e) => e.id), equals(['i4']));
      expect((await dao.getPantryItems(query: 'aguac')).map((e) => e.id), equals(['i1']));

      // Filters combined with FTS5 query.
      expect(
        (await dao.getPantryItems(query: 'arep', category: 'Desayuno', onlyFavorites: true))
            .map((e) => e.id),
        equals(['i1']),
      );
      expect(
        await dao.getPantryItems(query: 'arep', category: 'Bebidas'),
        isEmpty,
      );

      // Injection and malformed FTS5 syntax inputs never throw.
      for (final malicious in const [
        '*"OR 1=1--',
        'NEAR/3',
        'foo:bar',
        'name:arepa',
        '"unclosed',
        '((()))^+-*',
        "'; DROP TABLE pantry_items; --",
        'OR AND NOT NEAR',
      ]) {
        final res = await dao.getPantryItems(query: malicious);
        expect(res, isA<List<PantryItem>>());
      }
      final stillThere = await dao.getPantryItems();
      expect(stillThere.length, equals(4));
    });

    test('triggers keep pantry_fts synchronized on INSERT, UPDATE, REPLACE, and DELETE', () async {
      final db = await _openFreshV8();
      addTearDown(db.close);
      final dao = PantryDao(() async => db);

      final initial = PantryItem(id: 'sync-1', name: 'Avena Tradicional', calories: 150);
      await dao.insertPantryItem(initial);
      expect((await dao.getPantryItems(query: 'aven')).map((e) => e.id), equals(['sync-1']));

      await dao.updatePantryItem(initial.copyWith(name: 'Granola Crujiente'));
      expect(await dao.getPantryItems(query: 'aven'), isEmpty);
      expect((await dao.getPantryItems(query: 'granol')).map((e) => e.id), equals(['sync-1']));

      // INSERT OR REPLACE relies on PRAGMA recursive_triggers = ON so AFTER DELETE fires.
      await dao.insertPantryItem(PantryItem(id: 'sync-1', name: 'Quinoa Orgánica', calories: 220));
      expect(await dao.getPantryItems(query: 'granol'), isEmpty);
      expect((await dao.getPantryItems(query: 'quino')).map((e) => e.id), equals(['sync-1']));

      await dao.deletePantryItem('sync-1');
      expect(await dao.getPantryItems(query: 'quino'), isEmpty);

      final integrity = await db.rawQuery(
        "INSERT INTO pantry_fts(pantry_fts) VALUES('integrity-check');",
      );
      expect(integrity, isEmpty);
    });

    test('backfills existing rows on upgrade/open and safely skips legacy schemas', () async {
      final db = await _openPreFtsV8();
      addTearDown(db.close);

      await db.insert('pantry_items', {
        'id': 'pre-1',
        'name': 'Café Tostado Preexistente',
        'brand': 'Origen',
        'calories': 5.0,
        'protein': 0.0,
        'carbs': 0.0,
        'fat': 0.0,
        'match_keywords': 'espresso',
        'search_text': 'cafe tostado preexistente origen espresso',
      });

      expect(await PantryFts5Helper.ensureFts5Once(db), isTrue);
      expect(await PantryFts5Helper.ensureFts5Once(db), isTrue);

      final dao = PantryDao(() async => db);
      expect((await dao.getPantryItems(query: 'cafe')).map((e) => e.id), equals(['pre-1']));

      final legacyDb = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('CREATE TABLE pantry_items (id TEXT PRIMARY KEY, name TEXT NOT NULL);');
          },
        ),
      );
      addTearDown(legacyDb.close);
      expect(await PantryFts5Helper.ensureFts5(legacyDb), isFalse);
      expect(await PantryFts5Helper.isAvailable(legacyDb), isFalse);
    });

    test('forced LIKE fallback and runtime FTS5 failure fallback preserve result parity', () async {
      final db = await _openFreshV8();
      addTearDown(db.close);
      final ftsDao = PantryDao(() async => db);
      final likeDao = PantryDao(() async => db, forceLikeFallback: true);

      await ftsDao.insertPantryItem(
        PantryItem(id: 'p1', name: 'Arepa Reina Pepiada', brand: 'Casa', category: 'Desayuno', calories: 310),
      );
      await ftsDao.insertPantryItem(
        PantryItem(id: 'p2', name: 'Arepa de Queso', brand: 'Casa', category: 'Desayuno', calories: 260, isFavorite: true),
      );
      await ftsDao.insertPantryItem(
        PantryItem(id: 'p3', name: 'Café con Leche', brand: 'Valdez', category: 'Bebidas', calories: 90),
      );
      await ftsDao.insertPantryItem(
        PantryItem(id: 'p4', name: 'Atún Natural', brand: 'Mar', category: 'Proteína', calories: 120),
      );

      for (final q in const ['arep', 'café', 'atun', 'casa']) {
        final ftsIds = (await ftsDao.getPantryItems(query: q)).map((e) => e.id).toList();
        final likeIds = (await likeDao.getPantryItems(query: q)).map((e) => e.id).toList();
        expect(ftsIds, equals(likeIds), reason: 'Mismatch for query "$q"');
      }
      expect((await ftsDao.getPantryItems(query: 'arep ques')).map((e) => e.id), equals(['p2']));

      // Drop pantry_fts to simulate runtime failure after capability was cached true.
      await db.execute('DROP TABLE pantry_fts;');
      final recovered = await ftsDao.getPantryItems(query: 'arep');
      expect(recovered.map((e) => e.id), equals(['p2', 'p1']));
      expect(await PantryFts5Helper.isAvailable(db), isFalse);
    });

    test('transient SQLITE_BUSY error does not permanently disable FTS5', () async {
      expect(PantryFts5Helper.isPermanentFtsError('DatabaseException(database is locked)'), isFalse);
      expect(PantryFts5Helper.isPermanentFtsError('SQLITE_BUSY: table locked'), isFalse);
      expect(PantryFts5Helper.isPermanentFtsError('no such table: pantry_fts'), isTrue);
      expect(PantryFts5Helper.isPermanentFtsError('no such module: fts5'), isTrue);
      expect(PantryFts5Helper.isPermanentFtsError('fts5 syntax error'), isTrue);

      final db = await _openFreshV8();
      addTearDown(db.close);
      final realDao = PantryDao(() async => db);
      await realDao.insertPantryItem(
        PantryItem(id: 'b1', name: 'Arepa Dulce', calories: 250),
      );

      final flakyDb = _TransientBusyDatabase(db);
      final flakyDao = PantryDao(() async => flakyDb);
      final fallbackResult = await flakyDao.getPantryItems(query: 'arep');
      expect(fallbackResult.map((e) => e.id), equals(['b1']));
      expect(flakyDb.threwOnce, isTrue);
      // FTS5 remains available on flakyDb itself and succeeds via FTS5 on retry.
      expect(await PantryFts5Helper.isAvailable(flakyDb), isTrue);
      final retryResult = await flakyDao.getPantryItems(query: 'arep');
      expect(retryResult.map((e) => e.id), equals(['b1']));
      expect(flakyDb.ftsQueries, equals(2));
    });

    test('verifyRecursiveTriggersEnabled checks returned pragma row value', () async {
      final db = await _openFreshV8();
      addTearDown(db.close);
      expect(await DatabaseConnectionFactory.verifyRecursiveTriggersEnabled(db), isTrue);
      expect(await DatabaseConnectionFactory.verifyRecursiveTriggersEnabled(_PragmaStubDatabase(0)), isFalse);
      expect(await DatabaseConnectionFactory.verifyRecursiveTriggersEnabled(_PragmaStubDatabase(1)), isTrue);
    });
  });

  group('FTS5 vs LIKE Latency Benchmark', () {
    for (final rowCount in const [500, 5000]) {
      test('benchmarks $rowCount pantry rows (FTS5 vs LIKE fallback)', () async {
        final db = await _openFreshV8();
        addTearDown(db.close);
        await _seedBenchmarkRows(db, rowCount);

        final ftsDao = PantryDao(() async => db);
        final likeDao = PantryDao(() async => db, forceLikeFallback: true);
        const queries = ['arep', 'cafe', 'atun', 'platano', 'quino', 'lote042'];

        for (final q in queries) {
          final ftsIds = (await ftsDao.getPantryItems(query: q)).map((e) => e.id).toList();
          final likeIds = (await likeDao.getPantryItems(query: q)).map((e) => e.id).toList();
          expect(ftsIds, equals(likeIds), reason: 'Parity failed at $rowCount rows for "$q"');
        }

        const rounds = 20;
        final ftsBroad = await _measureSearchLatency(ftsDao, queries, rounds);
        final likeBroad = await _measureSearchLatency(likeDao, queries, rounds);
        final broadSpeedup = likeBroad.avgUs / (ftsBroad.avgUs == 0 ? 1 : ftsBroad.avgUs);

        final selectiveQueries = [
          'lote${(rowCount ~/ 2).toString().padLeft(4, '0')}',
          'lote${(rowCount - 1).toString().padLeft(4, '0')}',
          'noexiste999',
        ];
        final ftsSel = await _measureSearchLatency(ftsDao, selectiveQueries, rounds);
        final likeSel = await _measureSearchLatency(likeDao, selectiveQueries, rounds);
        final selSpeedup = likeSel.avgUs / (ftsSel.avgUs == 0 ? 1 : ftsSel.avgUs);

        debugPrint(
          '[Benchmark $rowCount rows | broad ${queries.length * rounds}q] '
          'FTS5=${ftsBroad.totalMs.toStringAsFixed(2)}ms (${ftsBroad.avgUs.toStringAsFixed(1)} us/q) | '
          'LIKE=${likeBroad.totalMs.toStringAsFixed(2)}ms (${likeBroad.avgUs.toStringAsFixed(1)} us/q) | '
          'speedup=${broadSpeedup.toStringAsFixed(2)}x',
        );
        debugPrint(
          '[Benchmark $rowCount rows | selective ${selectiveQueries.length * rounds}q] '
          'FTS5=${ftsSel.totalMs.toStringAsFixed(2)}ms (${ftsSel.avgUs.toStringAsFixed(1)} us/q) | '
          'LIKE=${likeSel.totalMs.toStringAsFixed(2)}ms (${likeSel.avgUs.toStringAsFixed(1)} us/q) | '
          'speedup=${selSpeedup.toStringAsFixed(2)}x',
        );
        expect(ftsBroad.totalMs, greaterThan(0));
        expect(likeBroad.totalMs, greaterThan(0));
        expect(ftsSel.totalMs, greaterThan(0));
        expect(likeSel.totalMs, greaterThan(0));
      });
    }
  });
}

class _TransientBusyDatabase extends Fake implements Database {
  final Database _inner;
  bool threwOnce = false;
  int ftsQueries = 0;

  _TransientBusyDatabase(this._inner);

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async {
    if (sql.contains('MATCH ?')) {
      ftsQueries++;
      if (!threwOnce) {
        threwOnce = true;
        throw Exception('DatabaseException(database is locked (code 5 SQLITE_BUSY))');
      }
    }
    return _inner.rawQuery(sql, arguments);
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) =>
      _inner.query(
        table,
        distinct: distinct,
        columns: columns,
        where: where,
        whereArgs: whereArgs,
        groupBy: groupBy,
        having: having,
        orderBy: orderBy,
        limit: limit,
        offset: offset,
      );
}

class _PragmaStubDatabase extends Fake implements DatabaseExecutor {
  final Object value;
  _PragmaStubDatabase(this.value);

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {}

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async =>
      [{'recursive_triggers': value}];
}
