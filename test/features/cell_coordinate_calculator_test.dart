import 'package:flutter_test/flutter_test.dart';
import 'package:ingress_cell_score/features/cells/domain/cell_coordinate_calculator.dart';

void main() {
  test('CellCoordinateCalculator berechnet NR02-GOLF-12 korrekt', () {
    final coords = CellCoordinateCalculator.locationFromName('NR02-GOLF-12');
    expect(coords.lat, 51.79362975236319);
    expect(coords.lng, 7.324140369249519);
  });

  test('CellCoordinateCalculator berechnet Namen korrekt', () {
    final name = CellCoordinateCalculator.nameFromLocation((
      lat: 51.487938,
      lng: 6.821265,
    ));
    expect(name, 'NR02-GOLF-12');
  });
}
