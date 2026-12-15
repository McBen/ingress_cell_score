import '../../../core/logging/app_log.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/intel_score_service.dart';

/// Schreibt jeden Score-Request mit Uhrzeit, Dauer und Ergebnis ins Log.
/// Reicht alles unverändert an den eigentlichen Service weiter.
class LoggingIntelScoreService implements IntelScoreService {
  LoggingIntelScoreService(this._inner);

  final IntelScoreService _inner;

  @override
  Future<CellScore> fetchCellScore({
    required double latitude,
    required double longitude,
  }) async {
    final watch = Stopwatch()..start();
    AppLog.write(
      'score-request',
      'Start lat=${latitude.toStringAsFixed(4)} '
          'lng=${longitude.toStringAsFixed(4)}',
    );
    try {
      final score = await _inner.fetchCellScore(
        latitude: latitude,
        longitude: longitude,
      );
      AppLog.write(
        'score-request',
        'OK nach ${watch.elapsedMilliseconds} ms: ${score.cell.name}, '
            'Cycle ${score.cycle.yearCycleName}, '
            '${score.checkpoints.length}/${Cycle.checkpointCount} Checkpoints',
      );
      return score;
    } catch (e) {
      // Nur der Typ: Meldungen könnten Sitzungsdaten enthalten.
      AppLog.write(
        'score-request',
        'Fehler nach ${watch.elapsedMilliseconds} ms: ${e.runtimeType}',
      );
      rethrow;
    }
  }
}
