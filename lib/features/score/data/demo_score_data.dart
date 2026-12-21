/// EXCLUSIVELY SYNTHETIC TEST DATA.
///
/// None of this originates from Ingress Intel. The values are freely calculated and
/// attached to a cell with `isDemo: true`, which the UI marks visibly.
library;

import '../../cells/domain/cell.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/faction.dart';
import '../domain/score_checkpoint.dart';
import '../domain/score_repository.dart';

const demoCellId = 'demo-cell';

/// Checkpoints intentionally missing in the older demo cycle.
const demoGaps = {7, 8, 19, 27, 29};

Cell demoCell() => Cell(
  id: demoCellId,
  name: 'DEMO-CELL',
  latitude: 0,
  longitude: 0,
  isDemo: true,
);

CellScore demoScore(Cycle cycle, {Set<int> missing = const {}}) {
  final checkpoints = [
    for (var cp = 1; cp <= Cycle.checkpointCount; cp++)
      if (!missing.contains(cp))
        ScoreCheckpoint(
          checkpoint: cp,
          enlightened: 38000 + cp * 620 + (cp * 1370) % 4300,
          resistance: 56000 - cp * 270 + (cp * 2210) % 5100,
          recordedAt: cycle.checkpointTime(cp),
        ),
  ];

  // Demo only: simple average of existing checkpoints.
  int mean(int Function(ScoreCheckpoint) value) =>
      checkpoints.fold<int>(0, (sum, c) => sum + value(c)) ~/
      checkpoints.length;

  return CellScore(
    cell: demoCell(),
    cycle: cycle,
    checkpoints: checkpoints,
    reported: FactionScore(
      enlightened: mean((c) => c.enlightened),
      resistance: mean((c) => c.resistance),
    ),
    updatedAt: cycle.endsAt,
  );
}

/// Creates two completed demo cycles on first startup: the last one
/// complete (35 checkpoints), the one before with gaps. If the user has already
/// selected a cell, nothing happens.
Future<void> seedDemoDataIfEmpty(
  ScoreRepository repository,
  DateTime now,
) async {
  if (await repository.selectedCell() != null) {
    return;
  }
  final complete = Cycle.containing(now).previous;
  await repository.saveScore(demoScore(complete.previous, missing: demoGaps));
  await repository.saveScore(demoScore(complete));
  await repository.selectCell(demoCellId);
}
