import '../../cells/domain/cell.dart';
import 'cycle.dart';
import 'faction.dart';
import 'score_checkpoint.dart';

/// Stand einer Cell in einem Cycle.
class CellScore {
  CellScore({
    required this.cell,
    required this.cycle,
    required Iterable<ScoreCheckpoint> checkpoints,
    required this.updatedAt,
    this.reported,
  }) : checkpoints = _normalize(checkpoints);

  final Cell cell;
  final Cycle cycle;

  /// Aufsteigend sortiert, ohne Duplikate. Fehlende Checkpoints fehlen
  /// einfach; sie werden nie durch 0 ersetzt.
  final List<ScoreCheckpoint> checkpoints;

  /// Der von der Quelle gemeldete Gesamtstand (`gameScore` bei Intel).
  ///
  /// Wird bewusst nicht aus [checkpoints] nachgerechnet: Wie der Server
  /// Lücken behandelt, ist nicht verifiziert.
  final FactionScore? reported;

  final DateTime updatedAt;

  ScoreCheckpoint? get latestCheckpoint =>
      checkpoints.isEmpty ? null : checkpoints.last;

  /// Werte für Checkpoint 1 bis 35; `null` steht für "nicht vorhanden".
  List<int?> series(Faction faction) {
    final values = List<int?>.filled(Cycle.checkpointCount, null);
    for (final c in checkpoints) {
      values[c.checkpoint - 1] = c.score.of(faction);
    }
    return values;
  }

  /// Bei doppelten Nummern gewinnt der neuere (bei Gleichstand der spätere)
  /// Eintrag.
  static List<ScoreCheckpoint> _normalize(Iterable<ScoreCheckpoint> input) {
    final byNumber = <int, ScoreCheckpoint>{};
    for (final c in input) {
      final existing = byNumber[c.checkpoint];
      if (existing == null || !c.recordedAt.isBefore(existing.recordedAt)) {
        byNumber[c.checkpoint] = c;
      }
    }
    final sorted = byNumber.values.toList()
      ..sort((a, b) => a.checkpoint.compareTo(b.checkpoint));
    return List.unmodifiable(sorted);
  }
}
