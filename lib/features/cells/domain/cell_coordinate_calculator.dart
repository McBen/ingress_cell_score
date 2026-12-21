/// Conversion between Ingress scoring cell names (e.g., "NR02-ALPHA-07")
/// and geographical positions.
///
/// Based on jonatkins' IITC plugin "regions.js". A scoring cell
/// is an S2 cell at level 6.
library;

import 'dart:math' as math;

/// Geographical coordinate in degrees.
typedef GeoLocation = ({double lat, double lng});

abstract final class CellCoordinateCalculator {
  static const List<String> faceNames = ['AF', 'AS', 'NR', 'PA', 'AM', 'ST'];

  static const List<String> codeWords = [
    'ALPHA',
    'BRAVO',
    'CHARLIE',
    'DELTA',
    'ECHO',
    'FOXTROT',
    'GOLF',
    'HOTEL',
    'JULIET',
    'KILO',
    'LIMA',
    'MIKE',
    'NOVEMBER',
    'PAPA',
    'ROMEO',
    'SIERRA', //
  ];

  static final RegExp _nameRegExp = RegExp(
    '^(?:(?:(${faceNames.join('|')})-?)?((?:1[0-6])|(?:0?[1-9]))-?)?'
    '(${codeWords.join('|')})'
    r'(?:-?((?:1[0-5])|(?:0?\d)))?$',
    caseSensitive: false,
  );

  /// Hilbert curve: state -> quadrant (i*2 + j) -> (position, next state).
  /// States 0..3 correspond to 'a'..'d' in the JavaScript original.
  static const List<List<(int, int)>> _hilbert = [
    [(0, 3), (1, 0), (3, 1), (2, 0)],
    [(2, 1), (1, 1), (3, 0), (0, 2)],
    [(2, 2), (3, 3), (1, 2), (0, 1)],
    [(0, 0), (3, 2), (1, 3), (2, 3)],
  ];

  /// Checks whether [name] is a valid S2 level 6 cell name.
  static bool isValidName(String name) {
    try {
      locationFromName(name);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Returns the center point of cell [name].
  ///
  /// Hyphens, spaces, leading zeros, and casing are ignored.
  /// If the face, or both face and number (e.g., "ALPHA-07"), are missing, they
  /// are inherited from [reference] (in the plugin, this is the center of the map).
  ///
  /// Throws a [FormatException] on invalid names, missing [reference]
  /// despite an incomplete name, and names without a final number
  /// (which would be a group of 16 cells, not a single cell).
  ///
  /// Throws an [ArgumentError] if [reference] is required but invalid.
  static GeoLocation locationFromName(String name, {GeoLocation? reference}) {
    final match = _nameRegExp.firstMatch(name.replaceAll(RegExp(r'\s+'), ''));
    if (match == null) {
      throw FormatException('Ungültiger Zellenname', name);
    }

    var faceName = match[1]?.toUpperCase();
    var regionText = match[2];
    final codeWord = match[3]!.toUpperCase();
    final numberText = match[4];
    if (numberText == null) {
      throw FormatException('Zellennummer (0-15) fehlt', name);
    }

    if (faceName == null || regionText == null) {
      if (reference == null) {
        throw FormatException(
          'Unvollständiger Zellenname ohne Referenzposition',
          name,
        );
      }
      final current = nameFromLocation(reference);
      faceName ??= current.substring(0, 2);
      regionText ??= current.substring(2, 4);
    }

    final face = faceNames.indexOf(faceName);
    var i = int.parse(regionText) - 1;
    var j = codeWords.indexOf(codeWord);
    // For odd faces, number and code word are swapped.
    if (face.isOdd) (i, j) = (j, i);

    // Determine Hilbert state after the first 4 levels ...
    var state = face.isOdd ? 3 : 0;
    for (var bit = 3; bit >= 0; bit--) {
      final quad = ((i >> bit) & 1) * 2 + ((j >> bit) & 1);
      state = _hilbert[state][quad].$2;
    }

    // ... and resolve the last 2 levels from the number (0..15) in reverse.
    final number = int.parse(numberText);
    for (final position in [number ~/ 4, number % 4]) {
      final quad = _hilbert[state].indexWhere((e) => e.$1 == position);
      i = (i << 1) | (quad >> 1);
      j = (j << 1) | (quad & 1);
      state = _hilbert[state][quad].$2;
    }

    // Center point of the level 6 cell (64 x 64 cells per face).
    final u = _stToUv((i + 0.5) / 64);
    final v = _stToUv((j + 0.5) / 64);
    return _xyzToLocation(_faceUvToXyz(face, u, v));
  }

  /// Returns the name of the scoring cell containing [location].
  ///
  /// Throws an [ArgumentError] if the latitude is not between -90 and 90
  /// or if any coordinate is not finite.
  static String nameFromLocation(GeoLocation location) {
    if (!location.lat.isFinite ||
        !location.lng.isFinite ||
        location.lat.abs() > 90) {
      throw ArgumentError.value(location, 'location', 'Ungültige Koordinate');
    }
    final (face, u, v) = _locationToFaceUv(location);
    final i = _stToIj(_uvToSt(u));
    final j = _stToIj(_uvToSt(v));

    var region = i >> 2;
    var word = j >> 2;
    if (face.isOdd) (region, word) = (word, region);

    var state = face.isOdd ? 3 : 0;
    final positions = <int>[];
    for (var bit = 5; bit >= 0; bit--) {
      final quad = ((i >> bit) & 1) * 2 + ((j >> bit) & 1);
      final (pos, next) = _hilbert[state][quad];
      positions.add(pos);
      state = next;
    }
    final number = positions[4] * 4 + positions[5];

    String pad(int n) => n.toString().padLeft(2, '0');
    return '${faceNames[face]}${pad(region + 1)}-${codeWords[word]}-${pad(number)}';
  }

  static (int, double, double) _locationToFaceUv(GeoLocation p) {
    final phi = p.lat * math.pi / 180;
    final theta = p.lng * math.pi / 180;
    final x = math.cos(theta) * math.cos(phi);
    final y = math.sin(theta) * math.cos(phi);
    final z = math.sin(phi);

    var face = x.abs() > y.abs()
        ? (x.abs() > z.abs() ? 0 : 2)
        : (y.abs() > z.abs() ? 1 : 2);
    if ([x, y, z][face] < 0) face += 3;

    final (u, v) = switch (face) {
      0 => (y / x, z / x),
      1 => (-x / y, z / y),
      2 => (-x / z, -y / z),
      3 => (z / x, y / x),
      4 => (z / y, -x / y),
      _ => (-y / z, -x / z),
    };
    return (face, u, v);
  }

  static (double, double, double) _faceUvToXyz(int face, double u, double v) =>
      switch (face) {
        0 => (1.0, u, v),
        1 => (-u, 1.0, v),
        2 => (-u, -v, 1.0),
        3 => (-1.0, -v, -u),
        4 => (v, -1.0, -u),
        _ => (v, u, -1.0),
      };

  static GeoLocation _xyzToLocation((double, double, double) p) {
    final (x, y, z) = p;
    return (
      lat: math.atan2(z, math.sqrt(x * x + y * y)) * 180 / math.pi,
      lng: math.atan2(y, x) * 180 / math.pi,
    );
  }

  static double _stToUv(double st) =>
      st >= 0.5 ? (4 * st * st - 1) / 3 : (1 - 4 * (1 - st) * (1 - st)) / 3;

  static double _uvToSt(double uv) =>
      uv >= 0 ? 0.5 * math.sqrt(1 + 3 * uv) : 1 - 0.5 * math.sqrt(1 - 3 * uv);

  static int _stToIj(double st) => (st * 64).floor().clamp(0, 63);
}
