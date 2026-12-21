import '../../cells/domain/cell.dart';
import 'cycle.dart';
import 'faction.dart';
import 'score_checkpoint.dart';

/// State of a cell in a cycle.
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

  /// Sorted ascending, without duplicates. Missing checkpoints are simply
  /// absent; they are never replaced by 0.
  final List<ScoreCheckpoint> checkpoints;

  /// The total score reported by the source (`gameScore` in Intel).
  ///
  /// Intentionally not recalculated from [checkpoints]: how the server
  /// handles gaps is not verified.
  final FactionScore? reported;

  final DateTime updatedAt;

  ScoreCheckpoint? get latestCheckpoint =>
      checkpoints.isEmpty ? null : checkpoints.last;

  /// Values for checkpoints 1 to 35; `null` stands for "not available".
  List<int?> series(Faction faction) {
    final values = List<int?>.filled(Cycle.checkpointCount, null);
    for (final c in checkpoints) {
      values[c.checkpoint - 1] = c.score.of(faction);
    }
    return values;
  }

  /// In case of duplicate numbers, the newer entry wins (or the later one
  /// on a tie).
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
