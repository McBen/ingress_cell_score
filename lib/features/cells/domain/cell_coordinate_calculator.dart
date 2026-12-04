/// Umrechnung zwischen Ingress-Scoring-Zellnamen (z. B. "NR02-ALPHA-07")
/// und geografischen Positionen.
///
/// Basiert auf dem IITC-Plugin "regions.js" von jonatkins. Eine Scoring-Zelle
/// ist eine S2-Zelle auf Level 6.
library;

import 'dart:math' as math;

/// Geografische Koordinate in Grad.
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

  /// Hilbert-Kurve: Zustand -> Quadrant (i*2 + j) -> (Position, Folgezustand).
  /// Die Zustände 0..3 entsprechen 'a'..'d' im JavaScript-Original.
  static const List<List<(int, int)>> _hilbert = [
    [(0, 3), (1, 0), (3, 1), (2, 0)],
    [(2, 1), (1, 1), (3, 0), (0, 2)],
    [(2, 2), (3, 3), (1, 2), (0, 1)],
    [(0, 0), (3, 2), (1, 3), (2, 3)],
  ];

  /// Prüft, ob [name] ein gültiger S2 Level 6 Zellenname ist.
  static bool isValidName(String name) {
    try {
      locationFromName(name);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Liefert den Mittelpunkt der Zelle [name].
  ///
  /// Bindestriche, Leerzeichen, führende Nullen und Groß-/Kleinschreibung sind
  /// egal. Fehlen Face bzw. Face und Nummer (z. B. "ALPHA-07"), werden sie aus
  /// [reference] übernommen (im Plugin ist das die Kartenmitte).
  ///
  /// Wirft eine [FormatException] bei ungültigem Namen, bei fehlender
  /// [reference] trotz unvollständigem Namen und bei Namen ohne letzte Nummer
  /// (das wäre eine Gruppe aus 16 Zellen, keine einzelne Zelle).
  ///
  /// Wirft einen [ArgumentError], wenn [reference] benötigt wird, aber
  /// ungültig ist.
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
    // Bei ungeraden Faces sind Nummer und Codewort vertauscht.
    if (face.isOdd) (i, j) = (j, i);

    // Hilbert-Zustand nach den ersten 4 Ebenen bestimmen ...
    var state = face.isOdd ? 3 : 0;
    for (var bit = 3; bit >= 0; bit--) {
      final quad = ((i >> bit) & 1) * 2 + ((j >> bit) & 1);
      state = _hilbert[state][quad].$2;
    }

    // ... und die letzten 2 Ebenen aus der Nummer (0..15) rückwärts auflösen.
    final number = int.parse(numberText);
    for (final position in [number ~/ 4, number % 4]) {
      final quad = _hilbert[state].indexWhere((e) => e.$1 == position);
      i = (i << 1) | (quad >> 1);
      j = (j << 1) | (quad & 1);
      state = _hilbert[state][quad].$2;
    }

    // Mittelpunkt der Level-6-Zelle (64 x 64 Zellen pro Face).
    final u = _stToUv((i + 0.5) / 64);
    final v = _stToUv((j + 0.5) / 64);
    return _xyzToLocation(_faceUvToXyz(face, u, v));
  }

  /// Liefert den Namen der Scoring-Zelle, die [location] enthält.
  ///
  /// Wirft einen [ArgumentError], wenn der Breitengrad nicht in -90..90 liegt
  /// oder eine Koordinate nicht endlich ist.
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
