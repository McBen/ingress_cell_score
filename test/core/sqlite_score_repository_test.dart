import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ingress_cell_score/core/database/app_database.dart';
import 'package:ingress_cell_score/features/cells/domain/cell.dart';
import 'package:ingress_cell_score/features/score/data/demo_score_data.dart';
import 'package:ingress_cell_score/features/score/data/sqlite_score_repository.dart';
import 'package:ingress_cell_score/features/score/domain/cell_score.dart';
import 'package:ingress_cell_score/features/score/domain/cycle.dart';
import 'package:ingress_cell_score/features/score/domain/faction.dart';
import 'package:ingress_cell_score/features/score/domain/score_checkpoint.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const cycle = Cycle(2850);

Cell cell(String id) =>
    Cell(id: id, name: 'Cell $id', latitude: 1, longitude: 2);

CellScore score(
  Map<int, int> enlightened, {
  Cycle inCycle = cycle,
  int hour = 1,
  FactionScore? reported,
}) {
  final time = DateTime.utc(2026, 1, 1, hour);
  return CellScore(
    cell: cell('a'),
    cycle: inCycle,
    updatedAt: time,
    reported: reported,
    checkpoints: [
      for (final entry in enlightened.entries)
        ScoreCheckpoint(
          checkpoint: entry.key,
          enlightened: entry.value,
          resistance: 1,
          recordedAt: time,
        ),
    ],
  );
}

void main() {
  setUpAll(sqfliteFfiInit);

  group('SQLite', () {
    late Database db;
    late SqliteScoreRepository repository;

    setUp(() async {
      db = await openAppDatabase(
        databaseFactoryFfi,
        inMemoryDatabasePath,
        singleInstance: false,
      );
      repository = SqliteScoreRepository(db);
    });

    tearDown(() => db.close());

    Future<List<int>> values([Cycle inCycle = cycle]) async {
      final loaded = await repository.loadScore('a', inCycle);
      return [for (final c in loaded!.checkpoints) c.enlightened];
    }

    test('keine doppelten Checkpoints', () async {
      await repository.saveScore(score({1: 10, 2: 20}));
      await repository.saveScore(score({1: 10, 2: 20}, hour: 2));
      expect(await db.query('checkpoints'), hasLength(2));
    });

    test('neuere Werte aktualisieren, ältere nicht', () async {
      await repository.saveScore(score({1: 10}, hour: 2));
      await repository.saveScore(score({1: 11}, hour: 3));
      await repository.saveScore(score({1: 5}, hour: 1));
      expect(await values(), [11]);
    });

    test('unvollständige Antwort löscht nichts', () async {
      final total = FactionScore(enlightened: 15, resistance: 1);
      await repository.saveScore(score({1: 10, 2: 20}, reported: total));
      await repository.saveScore(score({3: 30}, hour: 2));

      expect(await values(), [10, 20, 30]);
      final loaded = await repository.loadScore('a', cycle);
      expect(loaded!.reported!.enlightened, 15);
    });

    test('alte Cycles bleiben erhalten', () async {
      final next = Cycle(cycle.id + 1);
      await repository.saveScore(score({1: 10}));
      await repository.saveScore(score({1: 99}, inCycle: next, hour: 2));

      expect(await repository.cyclesFor('a'), [next, cycle]);
      expect(await values(), [10]);
      expect(await values(next), [99]);
    });

    test('genau eine Cell ist ausgewählt', () async {
      await repository.saveCell(cell('a'));
      await repository.saveCell(cell('b'));
      await repository.selectCell('a');
      await repository.selectCell('b');
      await repository.saveCell(cell('b'));

      expect((await repository.selectedCell())!.id, 'b');
      expect(await db.query('cells', where: 'selected = 1'), hasLength(1));
      expect(
        (await db.query('settings')).single['selected_cell_id'],
        'b',
      );

      await expectLater(repository.selectCell('zzz'), throwsStateError);
      expect((await repository.selectedCell())!.id, 'b');
    });

    test('Demo- und echte Daten mischen sich nicht', () async {
      await repository.saveCell(demoCell());
      await expectLater(repository.saveCell(cell(demoCellId)), throwsStateError);
    });

    test('Demo-Seed ist wiederholbar und respektiert eine Auswahl', () async {
      final now = DateTime.utc(2026, 11, 27, 8);
      await seedDemoDataIfEmpty(repository, now);
      await seedDemoDataIfEmpty(repository, now);
      expect(await repository.cyclesFor(demoCellId), hasLength(2));
      expect(await db.query('checkpoints'), hasLength(35 + 30));
    });

    test('Schema weist ungültige Werte zurück', () async {
      await repository.saveScore(score({1: 10}));
      await expectLater(
        db.insert('checkpoints', {
          'cell_id': 'a',
          'cycle_id': cycle.id,
          'checkpoint': 36,
          'enlightened': 1,
          'resistance': 1,
          'recorded_at': 0,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });
  });

  test('Daten und Auswahl überleben einen Neustart', () async {
    final directory = await Directory.systemTemp.createTemp('ics_test');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/restart.db';

    var db = await openAppDatabase(databaseFactoryFfi, path);
    var repository = SqliteScoreRepository(db);
    await repository.saveScore(score({1: 10}));
    await repository.selectCell('a');
    await db.close();

    db = await openAppDatabase(databaseFactoryFfi, path);
    repository = SqliteScoreRepository(db);
    expect((await repository.selectedCell())!.id, 'a');
    expect(
      (await repository.loadScore('a', cycle))!.checkpoints,
      hasLength(1),
    );
    await db.close();
  });
}
