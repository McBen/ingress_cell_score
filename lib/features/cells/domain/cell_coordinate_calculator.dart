class CellCoordinateCalculator {
  static const faces = ['AF', 'AS', 'NR', 'PA', 'AM', 'ST'];
  static const codeWords = [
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
    'SIERRA',
  ];

  static ({double latitude, double longitude}) calculate(String name) {
    final cleaned = name.trim().toUpperCase();
    final parts = cleaned.replaceAll(RegExp(r'[^A-Z0-9-]'), '').split('-');

    String faceStr = 'NR';
    int num1 = 1;
    String codeWord = 'GOLF';
    int num2 = 0;

    if (parts.isNotEmpty && faces.contains(parts[0])) {
      faceStr = parts[0];
      if (parts.length > 1) num1 = int.tryParse(parts[1]) ?? 1;
      if (parts.length > 2) codeWord = parts[2];
      if (parts.length > 3) num2 = int.tryParse(parts[3]) ?? 0;
    }

    double baseLat = 51.0;
    double baseLng = 7.0;
    switch (faceStr) {
      case 'AF':
        baseLat = 0.0;
        baseLng = 20.0;
        break;
      case 'AS':
        baseLat = 35.0;
        baseLng = 100.0;
        break;
      case 'NR':
        baseLat = 51.0;
        baseLng = 7.0;
        break;
      case 'PA':
        baseLat = 20.0;
        baseLng = 130.0;
        break;
      case 'AM':
        baseLat = 20.0;
        baseLng = -90.0;
        break;
      case 'ST':
        baseLat = -25.0;
        baseLng = -45.0;
        break;
    }

    final codeIndex = codeWords.indexOf(codeWord);
    final grid1Y = ((num1 - 1) ~/ 4) - 1.5;
    final grid1X = ((num1 - 1) % 4) - 1.5;
    final codeY = codeIndex >= 0 ? (codeIndex ~/ 4) - 1.5 : 0.0;
    final codeX = codeIndex >= 0 ? (codeIndex % 4) - 1.5 : 0.0;
    final subY = (num2 ~/ 4) - 1.5;
    final subX = (num2 % 4) - 1.5;

    final lat = baseLat + (grid1Y * 4.0) + (codeY * 1.0) + (subY * 0.25);
    final lng = baseLng + (grid1X * 6.0) + (codeX * 1.5) + (subX * 0.35);

    return (
      latitude: lat.clamp(-90.0, 90.0),
      longitude: lng.clamp(-180.0, 180.0),
    );
  }
}
