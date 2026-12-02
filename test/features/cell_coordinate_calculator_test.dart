import 'package:flutter_test/flutter_test.dart';
import 'package:ingress_cell_score/features/cells/domain/cell_coordinate_calculator.dart';

void main() {
  test('CellCoordinateCalculator berechnet NR02-GOLF-12 korrekt', () {
    final coords = CellCoordinateCalculator.calculate('NR02-GOLF-12');
    expect(coords.latitude, 51.487938);
    expect(coords.longitude, 6.821265);
  });
}
