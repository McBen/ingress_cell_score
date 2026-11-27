import 'package:sqflite/sqlite_api.dart';

import 'schema.dart';

const databaseFileName = 'ingress_cell_score.db';

/// [factory] wird injiziert, damit Tests dieselbe Datenbank mit
/// `sqflite_common_ffi` auf dem Entwicklungsrechner öffnen können.
Future<Database> openAppDatabase(
  DatabaseFactory factory,
  String path, {
  bool singleInstance = true,
}) {
  return factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: schemaVersion,
      singleInstance: singleInstance,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        for (final statement in createStatements) {
          await db.execute(statement);
        }
      },
    ),
  );
}
