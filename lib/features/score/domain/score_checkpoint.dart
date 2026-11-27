import 'cycle.dart';
import 'faction.dart';

class ScoreCheckpoint {
  ScoreCheckpoint({
    required this.checkpoint,
    required int enlightened,
    required int resistance,
    required this.recordedAt,
  }) : score = FactionScore(
          enlightened: enlightened,
          resistance: resistance,
        ) {
    RangeError.checkValueInInterval(
      checkpoint,
      1,
      Cycle.checkpointCount,
      'checkpoint',
    );
  }

  /// 1 bis 35.
  final int checkpoint;
  final FactionScore score;
  final DateTime recordedAt;

  int get enlightened => score.enlightened;
  int get resistance => score.resistance;
  int get difference => score.difference;
}
