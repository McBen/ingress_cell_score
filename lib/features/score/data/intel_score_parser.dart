import 'dart:convert';

import '../../cells/domain/cell.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/faction.dart';
import '../domain/intel_score_service.dart';
import '../domain/score_checkpoint.dart';

class IntelScoreParser {
  const IntelScoreParser();

  CellScore parse(String jsonString, {required DateTime fetchedAt}) {
    late final Map<String, dynamic> jsonMap;
    try {
      jsonMap = json.decode(jsonString) as Map<String, dynamic>;
    } catch (_) {
      throw const IntelInvalidResponseException();
    }

    final result = jsonMap['result'];
    if (result is! Map<String, dynamic>) {
      throw const IntelInvalidResponseException();
    }

    final regionName = result['regionName'];
    if (regionName is! String || regionName.isEmpty) {
      throw const IntelInvalidResponseException();
    }

    double latitude = 0.0;
    double longitude = 0.0;
    final vertices = result['regionVertices'];
    if (vertices is List && vertices.isNotEmpty) {
      double sumLat = 0;
      double sumLng = 0;
      int count = 0;
      for (final v in vertices) {
        if (v is List && v.length >= 2) {
          final lat = v[0];
          final lng = v[1];
          if (lat is num && lng is num) {
            sumLat += lat.toDouble();
            sumLng += lng.toDouble();
            count++;
          }
        }
      }
      if (count > 0) {
        latitude = (sumLat / count) / 1e6;
        longitude = (sumLng / count) / 1e6;
      }
    }

    final cell = Cell(
      id: regionName,
      name: regionName,
      latitude: latitude,
      longitude: longitude,
    );

    FactionScore? reported;
    final gameScore = result['gameScore'];
    if (gameScore is List && gameScore.length >= 2) {
      try {
        final enl = int.parse(gameScore[0].toString());
        final res = int.parse(gameScore[1].toString());
        reported = FactionScore(enlightened: enl, resistance: res);
      } catch (_) {
        // Ignore parsing errors for reported score
      }
    }

    final history = result['scoreHistory'];
    if (history is! List) {
      throw const IntelInvalidResponseException();
    }
    if (history.isEmpty) {
      throw const IntelNoScoreDataException();
    }

    final checkpoints = <ScoreCheckpoint>[];
    int highestCheckpoint = 0;

    for (final item in history) {
      if (item is List && item.length >= 3) {
        try {
          final cpNum = int.parse(item[0].toString());
          final enl = int.parse(item[1].toString());
          final res = int.parse(item[2].toString());
          if (cpNum > highestCheckpoint) {
            highestCheckpoint = cpNum;
          }
          checkpoints.add(
            ScoreCheckpoint(
              checkpoint: cpNum,
              enlightened: enl,
              resistance: res,
              recordedAt: fetchedAt,
            ),
          );
        } catch (_) {
          // Skip invalid entries
        }
      }
    }

    if (checkpoints.isEmpty) {
      throw const IntelNoScoreDataException();
    }

    final cycle = Cycle.forSnapshot(
      fetchedAt: fetchedAt,
      highestCheckpoint: highestCheckpoint,
    );

    return CellScore(
      cell: cell,
      cycle: cycle,
      checkpoints: checkpoints,
      updatedAt: fetchedAt,
      reported: reported,
    );
  }
}
