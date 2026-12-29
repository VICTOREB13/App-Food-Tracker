import 'package:sqflite/sqflite.dart';
import '../ports/database_port.dart';

/// Legacy SQLite-aware extension of [IDatabasePort] exposing the raw [Database]
/// handle only for internal persistence helpers. Prefer [IDatabasePort] for domain code.
abstract interface class IDatabaseService implements IDatabasePort {
  /// Raw SQLite database handle for low-level DAO and queue helpers.
  Future<Database> get database;
}
