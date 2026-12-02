import 'package:ingress_cell_score/features/cells/domain/cell.dart';
import 'package:ingress_cell_score/features/score/domain/cell_score.dart';
import 'package:ingress_cell_score/features/score/domain/cycle.dart';
import 'package:ingress_cell_score/features/score/domain/score_repository.dart';

/// Minimaler Ersatz für Widget-Tests. Die Merge-Regeln der echten
/// Implementierung prüft test/core/sqlite_score_repository_test.dart.
class InMemoryScoreRepository implements ScoreRepository {
  final _cells = <String, Cell>{};
  final _scores = <String, Map<int, CellScore>>{};
  String? _selected;

  @override
  Future<void> saveCell(Cell cell) async => _cells[cell.id] = cell;

  @override
  Future<void> selectCell(String cellId) async => _selected = cellId;

  @override
  Future<Cell?> selectedCell() async => _cells[_selected];

  @override
  Future<List<Cell>> allCells() async =>
      _cells.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<void> saveScore(CellScore score) async {
    await saveCell(score.cell);
    _scores.putIfAbsent(score.cell.id, () => {})[score.cycle.id] = score;
  }

  @override
  Future<List<Cycle>> cyclesFor(String cellId) async {
    final ids = (_scores[cellId]?.keys.toList() ?? [])
      ..sort((a, b) => b.compareTo(a));
    return [for (final id in ids) Cycle(id)];
  }

  @override
  Future<CellScore?> loadScore(String cellId, Cycle cycle) async =>
      _scores[cellId]?[cycle.id];
}
