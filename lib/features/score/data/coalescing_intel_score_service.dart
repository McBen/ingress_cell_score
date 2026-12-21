import '../domain/cell_score.dart';
import '../domain/intel_score_service.dart';

/// Coalesces concurrent fetches for the same cell: if a request is already
/// running for these coordinates, subsequent callers receive its result
/// instead of triggering a second request.
class CoalescingIntelScoreService implements IntelScoreService {
  CoalescingIntelScoreService(this._inner);

  final IntelScoreService _inner;
  final Map<String, Future<CellScore>> _inFlight = {};

  @override
  Future<CellScore> fetchCellScore({
    required double latitude,
    required double longitude,
  }) {
    final key =
        '${latitude.toStringAsFixed(5)},${longitude.toStringAsFixed(5)}';
    final running = _inFlight[key];
    if (running != null) return running;

    final future = _inner.fetchCellScore(
      latitude: latitude,
      longitude: longitude,
    );
    _inFlight[key] = future;
    future.then<void>((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_inFlight[key], future)) _inFlight.remove(key);
    });
    return future;
  }
}
