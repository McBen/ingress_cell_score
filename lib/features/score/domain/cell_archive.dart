import 'dart:convert';

import '../../cells/domain/cell.dart';
import 'cell_score.dart';
import 'cycle.dart';
import 'faction.dart';
import 'score_checkpoint.dart';
import 'score_repository.dart';

/// An export/import file is invalid or does not match the current cell.
/// [message] is intended for the user.
class ArchiveFormatException implements Exception {
  const ArchiveFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Result for a cycle from the import file.
class ImportItem {
  const ImportItem({
    required this.local,
    required this.merged,
    required this.addedCheckpoints,
    required this.changed,
  });

  /// Previous state, `null` if the cycle does not yet exist locally.
  final CellScore? local;

  /// Merged state that would be saved.
  final CellScore merged;

  /// Checkpoints that are currently missing locally.
  final int addedCheckpoints;

  /// `false` if the file contains nothing new.
  final bool changed;

  bool get isNew => local == null;
}

class ImportPlan {
  const ImportPlan(this.items);

  final List<ImportItem> items;

  int get newCycles => items.where((i) => i.isNew).length;
  int get extendedCycles => items.where((i) => !i.isNew && i.changed).length;
  int get unchangedCycles => items.where((i) => !i.changed).length;
  int get addedCheckpoints =>
      items.fold(0, (sum, i) => sum + i.addedCheckpoints);
  bool get hasChanges => items.any((i) => i.changed);
}

/// Export and import of a cell's stored data as a JSON file.
///
/// The import merges and never deletes local data: checkpoints are
/// combined by their number; in case of conflicts, the one with the newer
/// `recordedAt` wins (local wins on tie). The reported total score of a
/// cycle comes from the side with the newer `updatedAt`.
class CellArchive {
  CellArchive(this._repository);

  final ScoreRepository _repository;

  static const formatName = 'cellscore-cell-archive';
  static const formatVersion = 1;

  /// Protection against obviously corrupted or intentionally huge files.
  static const maxCycles = 5000;
  static const _maxCycleId = 100000;
  static final _maxMillis = DateTime.utc(2100).millisecondsSinceEpoch;

  // ---------------------------------------------------------------- Export

  Future<({String json, int cycles, int checkpoints})> export(
    Cell cell, {
    DateTime? now,
  }) async {
    final cycles = await _repository.cyclesFor(cell.id);
    final scores = <CellScore>[];
    // cyclesFor returns the newest first; the file is chronological.
    for (final cycle in cycles.reversed) {
      final score = await _repository.loadScore(cell.id, cycle);
      if (score != null) scores.add(score);
    }
    return (
      json: encode(cell, scores, now ?? DateTime.now()),
      cycles: scores.length,
      checkpoints: scores.fold(0, (sum, s) => sum + s.checkpoints.length),
    );
  }

  static String encode(Cell cell, List<CellScore> scores, DateTime exportedAt) {
    final document = <String, Object?>{
      'format': formatName,
      'version': formatVersion,
      'exportedAt': exportedAt.toUtc().toIso8601String(),
      'cell': {
        'id': cell.id,
        'name': cell.name,
        'latitude': cell.latitude,
        'longitude': cell.longitude,
      },
      'cycles': [
        for (final score in scores)
          {
            'cycleId': score.cycle.id,
            'updatedAt': score.updatedAt.millisecondsSinceEpoch,
            'reported': score.reported == null
                ? null
                : {
                    'enlightened': score.reported!.enlightened,
                    'resistance': score.reported!.resistance,
                  },
            'checkpoints': [
              for (final c in score.checkpoints)
                {
                  'checkpoint': c.checkpoint,
                  'enlightened': c.enlightened,
                  'resistance': c.resistance,
                  'recordedAt': c.recordedAt.millisecondsSinceEpoch,
                },
            ],
          },
      ],
    };
    return const JsonEncoder.withIndent(' ').convert(document);
  }

  // ---------------------------------------------------------------- Import

  /// Reads [text], validates it against [cell], and calculates what the import
  /// would change. Writes nothing.
  Future<ImportPlan> planImport(Cell cell, String text) async {
    final imported = decode(text, cell);
    final items = <ImportItem>[];
    for (final score in imported) {
      final local = await _repository.loadScore(cell.id, score.cycle);
      final merged = merge(local, score);
      items.add(
        ImportItem(
          local: local,
          merged: merged,
          addedCheckpoints: _addedCheckpoints(local, merged),
          changed: local == null || !_sameScore(local, merged),
        ),
      );
    }
    return ImportPlan(items);
  }

  Future<void> applyImport(ImportPlan plan) async {
    // Oldest first: saveScore remembers the last update timestamp; the one
    // written last should be the newest.
    final changed = plan.items.where((i) => i.changed).toList()
      ..sort((a, b) => a.merged.updatedAt.compareTo(b.merged.updatedAt));
    for (final item in changed) {
      await _repository.saveScore(item.merged);
    }
  }

  /// Merges [imported] into [local]; both belong to the same cycle.
  static CellScore merge(CellScore? local, CellScore imported) {
    if (local == null) return imported;

    final importedIsNewer = imported.updatedAt.isAfter(local.updatedAt);
    final newer = importedIsNewer ? imported : local;
    final older = importedIsNewer ? local : imported;

    return CellScore(
      cell: local.cell,
      cycle: local.cycle,
      // For the same checkpoint number, CellScore keeps the newer entry, or the later
      // one on a tie: therefore, local checkpoints are placed last.
      checkpoints: [...imported.checkpoints, ...local.checkpoints],
      updatedAt: newer.updatedAt,
      reported: newer.reported ?? older.reported,
    );
  }

  /// Reads and validates the file. All cycles are assigned to [target].
  static List<CellScore> decode(String text, Cell target) {
    final Object? root;
    try {
      root = jsonDecode(text);
    } on FormatException {
      throw const ArchiveFormatException('Die Datei ist kein gültiges JSON.');
    }
    if (root is! Map<String, Object?> || root['format'] != formatName) {
      throw const ArchiveFormatException(
        'Das ist keine CellScore-Exportdatei.',
      );
    }
    final version = root['version'];
    if (version is! int || version < 1) {
      throw const ArchiveFormatException('Die Dateiversion ist ungültig.');
    }
    if (version > formatVersion) {
      throw const ArchiveFormatException(
        'Die Datei stammt aus einer neueren App-Version.',
      );
    }

    final cellInfo = root['cell'];
    if (cellInfo is! Map<String, Object?> || cellInfo['id'] is! String) {
      throw const ArchiveFormatException('Die Zellen-Angabe fehlt.');
    }
    final fileCellId = cellInfo['id']! as String;
    if (fileCellId != target.id) {
      final fileName = cellInfo['name'];
      throw ArchiveFormatException(
        'Die Datei gehört zu "${fileName is String ? fileName : fileCellId}", '
        'ausgewählt ist "${target.name}". Bitte zuerst die passende Cell '
        'auswählen.',
      );
    }

    final cycles = root['cycles'];
    if (cycles is! List<Object?>) {
      throw const ArchiveFormatException('Die Cycle-Liste fehlt.');
    }
    if (cycles.length > maxCycles) {
      throw const ArchiveFormatException('Die Datei enthält zu viele Cycles.');
    }

    final seen = <int>{};
    final result = <CellScore>[];
    for (final entry in cycles) {
      if (entry is! Map<String, Object?>) {
        throw const ArchiveFormatException('Ein Cycle-Eintrag ist ungültig.');
      }
      final cycleId = _int(entry['cycleId'], 'cycleId', max: _maxCycleId);
      if (!seen.add(cycleId)) {
        throw ArchiveFormatException('Cycle $cycleId kommt doppelt vor.');
      }

      final reportedRaw = entry['reported'];
      FactionScore? reported;
      if (reportedRaw != null) {
        if (reportedRaw is! Map<String, Object?>) {
          throw ArchiveFormatException('Cycle $cycleId: Gesamtstand ungültig.');
        }
        reported = FactionScore(
          enlightened: _int(reportedRaw['enlightened'], 'enlightened'),
          resistance: _int(reportedRaw['resistance'], 'resistance'),
        );
      }

      final checkpointsRaw = entry['checkpoints'];
      if (checkpointsRaw is! List<Object?> ||
          checkpointsRaw.length > Cycle.checkpointCount) {
        throw ArchiveFormatException('Cycle $cycleId: Checkpoints ungültig.');
      }
      final checkpoints = <ScoreCheckpoint>[];
      for (final raw in checkpointsRaw) {
        if (raw is! Map<String, Object?>) {
          throw ArchiveFormatException('Cycle $cycleId: Checkpoint ungültig.');
        }
        checkpoints.add(
          ScoreCheckpoint(
            checkpoint: _int(
              raw['checkpoint'],
              'checkpoint',
              min: 1,
              max: Cycle.checkpointCount,
            ),
            enlightened: _int(raw['enlightened'], 'enlightened'),
            resistance: _int(raw['resistance'], 'resistance'),
            recordedAt: _time(raw['recordedAt'], 'recordedAt'),
          ),
        );
      }

      result.add(
        CellScore(
          cell: target,
          cycle: Cycle(cycleId),
          checkpoints: checkpoints,
          updatedAt: _time(entry['updatedAt'], 'updatedAt'),
          reported: reported,
        ),
      );
    }
    return result;
  }

  // ---------------------------------------------------------------- Helpers

  static int _int(Object? value, String name, {int min = 0, int? max}) {
    if (value is! int || value < min || (max != null && value > max)) {
      throw ArchiveFormatException('Ungültiger Wert für "$name".');
    }
    return value;
  }

  static DateTime _time(Object? value, String name) {
    final millis = _int(value, name, max: _maxMillis);
    return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
  }

  static int _addedCheckpoints(CellScore? local, CellScore merged) {
    if (local == null) return merged.checkpoints.length;
    final known = {for (final c in local.checkpoints) c.checkpoint};
    return merged.checkpoints
        .where((c) => !known.contains(c.checkpoint))
        .length;
  }

  static bool _sameScore(CellScore a, CellScore b) {
    if (a.updatedAt != b.updatedAt ||
        a.reported?.enlightened != b.reported?.enlightened ||
        a.reported?.resistance != b.reported?.resistance ||
        a.checkpoints.length != b.checkpoints.length) {
      return false;
    }
    for (var i = 0; i < a.checkpoints.length; i++) {
      final x = a.checkpoints[i];
      final y = b.checkpoints[i];
      if (x.checkpoint != y.checkpoint ||
          x.enlightened != y.enlightened ||
          x.resistance != y.resistance ||
          x.recordedAt != y.recordedAt) {
        return false;
      }
    }
    return true;
  }
}
