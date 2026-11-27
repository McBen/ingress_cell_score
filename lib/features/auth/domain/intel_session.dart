/// Session-Daten für Intel. Gehört ausschließlich in den sicheren
/// Plattformspeicher (ab Meilenstein 2), nie in SQLite oder Logs.
class IntelSession {
  const IntelSession({
    required this.sessionId,
    required this.csrfToken,
    required this.createdAt,
  });

  final String sessionId;
  final String csrfToken;
  final DateTime createdAt;

  /// Verhindert, dass Zugangsdaten versehentlich in Logs landen.
  @override
  String toString() =>
      'IntelSession(createdAt: ${createdAt.toIso8601String()}, '
      'credentials: <redacted>)';
}
