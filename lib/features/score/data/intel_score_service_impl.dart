import 'dart:convert';
import 'dart:developer' as developer;

import 'package:cellscore/core/logging/app_log.dart';
import 'package:http/http.dart' as http;

import '../../auth/data/intel_session_storage.dart';
import '../../auth/domain/intel_session.dart';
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
      developer.log(
        'IntelSession not found in secure storage',
        name: 'IntelScore',
      );
      throw const IntelSessionExpiredException();
    }

    developer.log(
      'Loaded session. Version: ${stored.version}, CSRF: ${stored.session.csrfToken}, Cookies length: ${stored.session.sessionId.length}',
      name: 'IntelScore',
    );

    final latE6 = (latitude * 1e6).round();
    final lngE6 = (longitude * 1e6).round();

    AppLog.write('score-request', 'send request');
    final uri = Uri.parse('https://intel.ingress.com/r/getRegionScoreDetails');

    try {
      return await _executeFetch(
        uri,
        stored.session,
        stored.version,
        latE6,
        lngE6,
      );
    } on IntelClientOutdatedException {
      developer.log(
        'Intel version is out of date. Attempting to fetch new version from intel.ingress.com...',
        name: 'IntelScore',
      );
      final newVersion = await _fetchNewVersion(stored.session);
      if (newVersion != null && newVersion.isNotEmpty) {
        developer.log(
          'Successfully fetched new version: $newVersion. Retrying score request...',
          name: 'IntelScore',
        );
        await _sessionStorage.save(stored.session, newVersion);
        return await _executeFetch(
          uri,
          stored.session,
          newVersion,
          latE6,
          lngE6,
        );
      }
      rethrow;
    } catch (e, st) {
      developer.log(
        'Error fetching cell score: $e\n$st',
        name: 'IntelScore',
        level: 1000,
      );
      if (e is IntelException) rethrow;
      throw const IntelUnreachableException();
    }
  }

  Future<CellScore> _executeFetch(
    Uri uri,
    IntelSession session,
    String version,
    int latE6,
    int lngE6,
  ) async {
    final requestBody = json.encode({
      'latE6': latE6,
      'lngE6': lngE6,
      'v': version,
    });

    developer.log(
      'Sending POST to $uri with body: $requestBody',
      name: 'IntelScore',
    );

    final response = await _httpClient.post(
      uri,
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'X-CSRFToken': session.csrfToken,
        'Cookie': session.sessionId,
        'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        'Referer': 'https://intel.ingress.com/',
        'Origin': 'https://intel.ingress.com/',
      },
      body: requestBody,
    );

    developer.log(
      'Response status: ${response.statusCode}',
      name: 'IntelScore',
    );
    developer.log(
      'Response body preview: ${response.body.substring(0, response.body.length > 500 ? 500 : response.body.length)}',
      name: 'IntelScore',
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
  }

  Future<String?> _fetchNewVersion(IntelSession session) async {
    try {
      AppLog.write('refresh', 'intel version mismatch');
      final response = await _httpClient.get(
        Uri.parse('https://intel.ingress.com/'),
        headers: {
          'Cookie': session.sessionId,
          'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
          'Referer': 'https://intel.ingress.com/',
        },
      );

      if (response.statusCode == 200) {
        final match = RegExp(r'gen_dashboard_([a-f0-9]+)\.js')
            .firstMatch(response.body);
        if (match != null) {
          AppLog.write('refresh', 'new version tag ${match.group(1)}');
          return match.group(1);
        }
      }
    } catch (e) {
      developer.log('Error fetching new version: $e', name: 'IntelScore');
    }
    return null;
  }
}
