import 'cell_score.dart';
import 'cycle.dart';
import 'faction.dart';

/// Statistics about who leads a cycle and what the other side would need.
///
/// Model: the cell score is the average of all 35 checkpoint values, so the
/// final winner is decided by the sum of all 35 checkpoints. Checkpoints that
/// are still to come are assumed to continue at the recent level (median of the
/// last 7 known checkpoints, like the trend line in the chart).
class ScoreStats {
  const ScoreStats._({
    required this.leader,
    required this.lead,
    required this.known,
    required this.left,
    required this.neededPerCheckpoint,
    required this.neededLevel,
    required this.average,
    required this.recent,
    required this.projectedFinal,
    required this.projectedLeader,
    required this.projectedMargin,
  });

  /// Faction in front, `null` on a tie or without data.
  final Faction? leader;

  /// Lead of [leader] in score points, as shown on the dashboard.
  final int lead;

  /// Number of stored checkpoints.
  final int known;

  /// Checkpoints that have not happened yet.
  final int left;

  /// How much more per checkpoint than the leader the other faction must score
  /// over the remaining checkpoints to overtake. `null` if nothing is left or
  /// there is no leader.
  final double? neededPerCheckpoint;

  /// What the other faction must score per checkpoint in absolute terms if the
  /// leader stays at its recent level.
  final double? neededLevel;

  /// Average checkpoint value so far, per faction.
  final Map<Faction, double> average;

  /// Median of the last 7 known checkpoints, per faction.
  final Map<Faction, double> recent;

  /// Projected final score, per faction.
  final Map<Faction, int> projectedFinal;
  final Faction? projectedLeader;
  final int projectedMargin;

  Faction? get trailing => switch (leader) {
    Faction.enlightened => Faction.resistance,
    Faction.resistance => Faction.enlightened,
    null => null,
  };

  bool get hasData => known > 0;

  factory ScoreStats.from(CellScore score, {DateTime? now}) {
    final checkpoints = score.checkpoints;
    final known = checkpoints.length;
    final left =
        Cycle.checkpointCount - score.cycle.elapsedCheckpoints(now ?? DateTime.now());

    final sum = <Faction, int>{for (final f in Faction.values) f: 0};
    for (final c in checkpoints) {
      for (final f in Faction.values) {
        sum[f] = sum[f]! + c.score.of(f);
      }
    }

    double median(Faction f) {
      final values = [
        for (final c in checkpoints) c.score.of(f).toDouble(),
      ];
      if (values.isEmpty) return 0;
      final recent = values.sublist(values.length > 7 ? values.length - 7 : 0)
        ..sort();
      final mid = recent.length ~/ 2;
      return recent.length.isOdd
          ? recent[mid]
          : (recent[mid - 1] + recent[mid]) / 2;
    }

    final average = <Faction, double>{
      for (final f in Faction.values) f: known == 0 ? 0 : sum[f]! / known,
    };
    final recent = <Faction, double>{
      for (final f in Faction.values) f: median(f),
    };

    // Who leads: the reported total (same as the dashboard) if there is one.
    final reported = score.reported;
    Faction? leader;
    int lead;
    if (reported != null) {
      leader = reported.leader;
      lead = reported.difference.abs();
    } else {
      final diff = sum[Faction.enlightened]! - sum[Faction.resistance]!;
      leader = diff > 0
          ? Faction.enlightened
          : diff < 0
          ? Faction.resistance
          : null;
      lead = (diff.abs() / Cycle.checkpointCount).round();
    }

    double? needed;
    double? level;
    if (leader != null && left > 0) {
      final other = leader == Faction.enlightened
          ? Faction.resistance
          : Faction.enlightened;
      final gap = sum[leader]! - sum[other]!; // in checkpoint points
      needed = (gap < 0 ? 0 : gap) / left;
      level = recent[leader]! + needed;
    }

    // Projection: the open checkpoints continue at the recent level.
    final projected = <Faction, int>{
      for (final f in Faction.values)
        f: ((sum[f]! + recent[f]! * left) / Cycle.checkpointCount).round(),
    };
    final projectedDiff =
        projected[Faction.enlightened]! - projected[Faction.resistance]!;

    return ScoreStats._(
      leader: leader,
      lead: lead,
      known: known,
      left: left,
      neededPerCheckpoint: needed,
      neededLevel: level,
      average: average,
      recent: recent,
      projectedFinal: projected,
      projectedLeader: projectedDiff > 0
          ? Faction.enlightened
          : projectedDiff < 0
          ? Faction.resistance
          : null,
      projectedMargin: projectedDiff.abs(),
    );
  }
}
