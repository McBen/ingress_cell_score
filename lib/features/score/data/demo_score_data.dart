/// AUSSCHLIESSLICH SYNTHETISCHE TESTDATEN.
///
/// Nichts hiervon stammt aus Ingress Intel. Die Werte sind frei berechnet und
/// hängen an einer Cell mit `isDemo: true`, die die UI sichtbar markiert.
library;

import '../../cells/domain/cell.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/faction.dart';
import '../domain/score_checkpoint.dart';
import '../domain/score_repository.dart';

const demoCellId = 'demo-cell';

/// Im älteren Demo-Cycle absichtlich fehlende Checkpoints.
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

  // Nur für die Demo: einfacher Mittelwert der vorhandenen Checkpoints.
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

/// Legt beim ersten Start zwei abgeschlossene Demo-Cycles an: den letzten
/// vollständig (35 Checkpoints), den davor mit Lücken. Hat der Nutzer bereits
/// eine Cell ausgewählt, passiert nichts.
Future<void> seedDemoDataIfEmpty(ScoreRepository repository, DateTime now) async {
  if (await repository.selectedCell() != null) {
    return;
  }
  final complete = Cycle.containing(now).previous;
  await repository.saveScore(demoScore(complete.previous, missing: demoGaps));
  await repository.saveScore(demoScore(complete));
  await repository.selectCell(demoCellId);
}
