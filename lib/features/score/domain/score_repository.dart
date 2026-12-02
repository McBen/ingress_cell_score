import '../../cells/domain/cell.dart';
import 'cell_score.dart';
import 'cycle.dart';

abstract interface class ScoreRepository {
  /// Legt die Cell an oder aktualisiert Name und Mittelpunkt. Die Auswahl
  /// bleibt unverändert.
  Future<void> saveCell(Cell cell);

  /// Macht genau diese Cell zur ausgewählten.
  Future<void> selectCell(String cellId);

  Future<Cell?> selectedCell();

  /// Alle gespeicherten Cells, alphabetisch nach Name.
  Future<List<Cell>> allCells();

  /// Führt [score] mit den gespeicherten Daten zusammen. Vorhandene
  /// Checkpoints, die in [score] fehlen, bleiben erhalten.
  Future<void> saveScore(CellScore score);

  /// Gespeicherte Cycles der Cell, neuester zuerst.
  Future<List<Cycle>> cyclesFor(String cellId);

  Future<CellScore?> loadScore(String cellId, Cycle cycle);
}
