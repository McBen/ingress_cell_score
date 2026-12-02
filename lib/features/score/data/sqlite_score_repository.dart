import 'package:sqflite/sqlite_api.dart';

import '../../../core/database/schema.dart' as sql;
import '../../cells/domain/cell.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/faction.dart';
import '../domain/score_checkpoint.dart';
import '../domain/score_repository.dart';

class SqliteScoreRepository implements ScoreRepository {
  SqliteScoreRepository(this._db);

  final Database _db;

  @override
  Future<void> saveCell(Cell cell) =>
      _db.transaction((txn) => _saveCell(txn, cell));

  @override
  Future<void> selectCell(String cellId) {
    return _db.transaction((txn) async {
      await txn.rawUpdate(sql.clearSelection);
      final changed = await txn.rawUpdate(sql.markSelected, [cellId]);
      if (changed != 1) {
        // Bricht die Transaktion ab; die alte Auswahl bleibt bestehen.
        throw StateError('Unbekannte Cell');
      }
      await txn.rawUpdate(sql.saveSelectedCellSetting, [cellId]);
    });
  }

  @override
  Future<Cell?> selectedCell() async {
    final rows = await _db.query('cells', where: 'selected = 1', limit: 1);
    return rows.isEmpty ? null : _cellFromRow(rows.single);
  }

  @override
  Future<List<Cell>> allCells() async {
    final rows = await _db.query('cells', orderBy: 'cell_name');
    return [for (final row in rows) _cellFromRow(row)];
  }

  @override
  Future<void> saveScore(CellScore score) {
    final cellId = score.cell.id;
    final cycle = score.cycle;
    final updatedAt = score.updatedAt.millisecondsSinceEpoch;

    return _db.transaction((txn) async {
      await _saveCell(txn, score.cell);
      await txn.rawInsert(sql.insertCycleIfMissing, [
        cycle.id,
        cycle.startsAt.millisecondsSinceEpoch,
        cycle.endsAt.millisecondsSinceEpoch,
      ]);

      for (final c in score.checkpoints) {
        final values = [
          cellId,
          cycle.id,
          c.checkpoint,
          c.enlightened,
          c.resistance,
          c.recordedAt.millisecondsSinceEpoch,
        ];
        await txn.rawUpdate(sql.updateCheckpoint, values);
        await txn.rawInsert(sql.insertCheckpointIfMissing, values);
      }

      final summary = [
        cellId,
        cycle.id,
        score.reported?.enlightened,
        score.reported?.resistance,
        updatedAt,
      ];
      await txn.rawUpdate(sql.updateCycleScore, summary);
      await txn.rawInsert(sql.insertCycleScoreIfMissing, summary);
      await txn.rawUpdate(sql.saveLastUpdate, [updatedAt]);
    });
  }

  @override
  Future<List<Cycle>> cyclesFor(String cellId) async {
    final rows = await _db.query(
      'cell_cycle_scores',
      columns: ['cycle_id'],
      where: 'cell_id = ?',
      whereArgs: [cellId],
      orderBy: 'cycle_id DESC',
    );
    return [for (final row in rows) Cycle(row['cycle_id']! as int)];
  }

  @override
  Future<CellScore?> loadScore(String cellId, Cycle cycle) {
    // Eine Transaktion, damit alle Abfragen denselben Stand sehen.
    return _db.transaction((txn) async {
      final cells = await txn.query(
        'cells',
        where: 'cell_id = ?',
        whereArgs: [cellId],
      );
      final summaries = await txn.query(
        'cell_cycle_scores',
        where: 'cell_id = ? AND cycle_id = ?',
        whereArgs: [cellId, cycle.id],
      );
      if (cells.isEmpty || summaries.isEmpty) {
        return null;
      }
      final rows = await txn.query(
        'checkpoints',
        where: 'cell_id = ? AND cycle_id = ?',
        whereArgs: [cellId, cycle.id],
        orderBy: 'checkpoint',
      );

      final summary = summaries.single;
      final enl = summary['enlightened'] as int?;
      final res = summary['resistance'] as int?;

      return CellScore(
        cell: _cellFromRow(cells.single),
        cycle: cycle,
        updatedAt: _time(summary['updated_at']),
        reported: enl == null || res == null
            ? null
            : FactionScore(enlightened: enl, resistance: res),
        checkpoints: [
          for (final row in rows)
            ScoreCheckpoint(
              checkpoint: row['checkpoint']! as int,
              enlightened: row['enlightened']! as int,
              resistance: row['resistance']! as int,
              recordedAt: _time(row['recorded_at']),
            ),
        ],
      );
    });
  }

  Future<void> _saveCell(DatabaseExecutor db, Cell cell) async {
    final existing = await db.query(
      'cells',
      columns: ['is_demo'],
      where: 'cell_id = ?',
      whereArgs: [cell.id],
    );
    if (existing.isEmpty) {
      await db.rawInsert(sql.insertCell, [
        cell.id,
        cell.name,
        cell.latitude,
        cell.longitude,
        cell.isDemo ? 1 : 0,
      ]);
      return;
    }
    // Demo- und echte Daten dürfen sich nie unter derselben ID mischen.
    if ((existing.single['is_demo'] == 1) != cell.isDemo) {
      throw StateError('Demo- und echte Cell teilen sich eine ID');
    }
    await db.rawUpdate(sql.updateCell, [
      cell.name,
      cell.latitude,
      cell.longitude,
      cell.id,
    ]);
  }

  Cell _cellFromRow(Map<String, Object?> row) => Cell(
    id: row['cell_id']! as String,
    name: row['cell_name']! as String,
    latitude: (row['latitude']! as num).toDouble(),
    longitude: (row['longitude']! as num).toDouble(),
    isSelected: row['selected'] == 1,
    isDemo: row['is_demo'] == 1,
  );

  DateTime _time(Object? millis) =>
      DateTime.fromMillisecondsSinceEpoch(millis! as int, isUtc: true);
}
