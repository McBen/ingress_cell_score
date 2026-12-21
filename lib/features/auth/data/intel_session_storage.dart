import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/logging/app_log.dart';
import '../domain/intel_session.dart';

class IntelSessionStorage {
  const IntelSessionStorage(this._storage);

  final FlutterSecureStorage _storage;

  static const _keySessionId = 'intel_session_id';
  static const _keyCsrfToken = 'intel_csrf_token';
  static const _keyVersion = 'intel_version';
  static const _keyCreatedAt = 'intel_created_at';

  Future<void> save(IntelSession session, String version) async {
    await _storage.write(key: _keySessionId, value: session.sessionId);
    await _storage.write(key: _keyCsrfToken, value: session.csrfToken);
    await _storage.write(key: _keyVersion, value: version);
    await _storage.write(
      key: _keyCreatedAt,
      value: session.createdAt.toIso8601String(),
    );
    // Only the timestamp, never the session ID or token.
    AppLog.write('intel-login', 'Anmeldung gespeichert');
  }

  Future<StoredIntelSession?> load() async {
    final sessionId = await _storage.read(key: _keySessionId);
    final csrfToken = await _storage.read(key: _keyCsrfToken);
    final version = await _storage.read(key: _keyVersion);
    final createdAtStr = await _storage.read(key: _keyCreatedAt);

    if (sessionId == null || csrfToken == null || version == null) {
      return null;
    }

    return StoredIntelSession(
      session: IntelSession(
        sessionId: sessionId,
        csrfToken: csrfToken,
        createdAt: createdAtStr != null
            ? DateTime.tryParse(createdAtStr) ?? DateTime.now()
            : DateTime.now(),
      ),
      version: version,
    );
  }

  Future<void> clear() async {
    await _storage.delete(key: _keySessionId);
    await _storage.delete(key: _keyCsrfToken);
    await _storage.delete(key: _keyVersion);
    await _storage.delete(key: _keyCreatedAt);
    AppLog.write('intel-login', 'Anmeldung gelöscht');
  }
}

class StoredIntelSession {
  const StoredIntelSession({required this.session, required this.version});
  final IntelSession session;
  final String version;
}
