/// Session data for Intel. Belongs exclusively in secure
/// platform storage, never in SQLite or logs.
class IntelSession {
  const IntelSession({
    required this.sessionId,
    required this.csrfToken,
    required this.createdAt,
  });

  final String sessionId;
  final String csrfToken;
  final DateTime createdAt;

  /// Prevents credentials from accidentally ending up in logs.
  @override
  String toString() =>
      'IntelSession(createdAt: ${createdAt.toIso8601String()}, '
      'credentials: <redacted>)';
}
