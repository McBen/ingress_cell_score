import '../../cells/domain/cell.dart';
import 'cell_score.dart';
import 'cycle.dart';

abstract interface class ScoreRepository {
  /// Creates the cell or updates name and center point. The selection
  /// remains unchanged.
  Future<void> saveCell(Cell cell);

  /// Makes this exact cell the selected one.
  Future<void> selectCell(String cellId);

  Future<Cell?> selectedCell();

  /// All saved cells, alphabetically by name.
  Future<List<Cell>> allCells();

  /// Merges [score] with the stored data. Existing checkpoints
  /// that are missing in [score] are retained.
  Future<void> saveScore(CellScore score);

  /// Saved cycles of the cell, newest first.
  Future<List<Cycle>> cyclesFor(String cellId);

  Future<CellScore?> loadScore(String cellId, Cycle cycle);
}
