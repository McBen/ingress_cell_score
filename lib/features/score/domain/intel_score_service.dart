import 'cell_score.dart';

/// Interchangeable data adapter. Intentionally without implementation in milestone 1,
/// see docs/INTEL_AUTH.md.
abstract class IntelScoreService {
  /// Throws an [IntelException] on problems.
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

/// Intel reports `error: "out of date"`: The version parameter is outdated.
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
