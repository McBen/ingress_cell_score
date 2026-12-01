import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../auth/data/intel_session_storage.dart';
import '../domain/cell_score.dart';
import '../domain/intel_score_service.dart';
import 'intel_score_parser.dart';

class IntelScoreServiceImpl implements IntelScoreService {
  IntelScoreServiceImpl(this._sessionStorage, {http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final IntelSessionStorage _sessionStorage;
  final http.Client _httpClient;
  final _parser = const IntelScoreParser();

  @override
  Future<CellScore> fetchCellScore({
    required double latitude,
    required double longitude,
  }) async {
    final stored = await _sessionStorage.load();
    if (stored == null) {
      throw const IntelSessionExpiredException();
    }

    final latE6 = (latitude * 1e6).round();
    final lngE6 = (longitude * 1e6).round();

    final uri = Uri.parse('https://intel.ingress.com/r/getRegionScoreDetails');

    try {
      final response = await _httpClient.post(
        uri,
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'X-CSRFToken': stored.session.csrfToken,
          'Cookie': stored.session.sessionId,
          'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        },
        body: json.encode({
          'latE6': latE6,
          'lngE6': lngE6,
          'v': stored.version,
        }),
      );

      if (response.statusCode == 403 || response.statusCode == 401) {
        throw const IntelSessionExpiredException();
      }
      if (response.statusCode == 429) {
        throw const IntelRateLimitedException();
      }
      if (response.statusCode != 200) {
        throw const IntelUnreachableException();
      }

      final body = response.body;
      if (body.contains('out of date')) {
        throw const IntelClientOutdatedException();
      }

      return _parser.parse(body, fetchedAt: DateTime.now());
    } catch (e) {
      if (e is IntelException) rethrow;
      throw const IntelUnreachableException();
    }
  }
}
