import 'dart:convert';

import '../../score/domain/cell_score.dart';
import '../../score/domain/faction.dart';

/// Versionierter JSON-Vertrag zwischen Flutter und den nativen Widgets
/// (Meilensteine 6 und 7).
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.cellName,
    required this.cycleId,
    required this.reported,
    required this.history,
    required this.updatedAt,
    required this.isDemo,
  });

  factory WidgetSnapshot.fromCellScore(CellScore score) => WidgetSnapshot(
        cellName: score.cell.name,
        cycleId: score.cycle.id,
        reported: score.reported,
        history: [
          for (final c in score.checkpoints)
            [c.checkpoint, c.enlightened, c.resistance],
        ],
        updatedAt: score.updatedAt.toUtc(),
        isDemo: score.cell.isDemo,
      );

  /// Wirft [FormatException] bei unbekannter Version oder falschem Aufbau.
  factory WidgetSnapshot.decode(String source) {
    final json = jsonDecode(source);
    if (json is! Map<String, dynamic> ||
        json['schemaVersion'] != schemaVersion) {
      throw const FormatException('Unbekannter Widget-Snapshot');
    }
    final cellName = json['cellName'];
    final cycleId = json['cycleId'];
    final enl = json['enlightened'];
    final res = json['resistance'];
    final history = json['history'];
    final updatedAt = json['updatedAt'];
    final isDemo = json['isDemo'];
    if (cellName is! String ||
        cycleId is! int ||
        history is! List ||
        updatedAt is! String ||
        isDemo is! bool) {
      throw const FormatException('Unvollständiger Widget-Snapshot');
    }
    return WidgetSnapshot(
      cellName: cellName,
      cycleId: cycleId,
      reported: enl is int && res is int
          ? FactionScore(enlightened: enl, resistance: res)
          : null,
      history: [for (final row in history) _row(row)],
      updatedAt: DateTime.parse(updatedAt),
      isDemo: isDemo,
    );
  }

  static const schemaVersion = 1;

  final String cellName;
  final int cycleId;
  final FactionScore? reported;

  /// Zeilen `[checkpoint, enl, res]`, nur für vorhandene Checkpoints.
  final List<List<int>> history;
  final DateTime updatedAt;
  final bool isDemo;

  String encode() => jsonEncode({
        'schemaVersion': schemaVersion,
        'cellName': cellName,
        'cycleId': cycleId,
        'enlightened': reported?.enlightened,
        'resistance': reported?.resistance,
        'difference': reported?.difference,
        'leader': reported?.leader?.label,
        'history': history,
        'updatedAt': updatedAt.toIso8601String(),
        'isDemo': isDemo,
      });

  static List<int> _row(Object? row) {
    if (row is List && row.length == 3 && row.every((v) => v is int)) {
      return row.cast<int>();
    }
    throw const FormatException('Ungültige Verlaufszeile');
  }
}
