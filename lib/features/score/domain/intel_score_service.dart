import 'cell_score.dart';

/// Austauschbarer Datenadapter. In Meilenstein 1 absichtlich ohne
/// Implementierung, siehe docs/INTEL_AUTH.md.
abstract class IntelScoreService {
  /// Wirft bei Problemen eine [IntelException].
  Future<CellScore> fetchCellScore({
    required double latitude,
    required double longitude,
  });
}

sealed class IntelException implements Exception {
  const IntelException();
}

final class IntelOfflineException extends IntelException {
  const IntelOfflineException();
}

final class IntelUnreachableException extends IntelException {
  const IntelUnreachableException();
}

final class IntelSessionExpiredException extends IntelException {
  const IntelSessionExpiredException();
}

/// Intel meldet `error: "out of date"`: Der Versionsparameter ist veraltet.
final class IntelClientOutdatedException extends IntelException {
  const IntelClientOutdatedException();
}

final class IntelInvalidResponseException extends IntelException {
  const IntelInvalidResponseException();
}

final class IntelNoScoreDataException extends IntelException {
  const IntelNoScoreDataException();
}

final class IntelRateLimitedException extends IntelException {
  const IntelRateLimitedException();
}
