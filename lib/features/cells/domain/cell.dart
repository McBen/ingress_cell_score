/// Eine Ingress-Scoring-Cell.
///
/// [id] bleibt ein String: S2-Cell-IDs sind vorzeichenlose 64-Bit-Werte und
/// passen nicht verlustfrei in vorzeichenbehaftete Integer.
class Cell {
  Cell({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.isSelected = false,
    this.isDemo = false,
  }) {
    if (id.isEmpty) {
      throw ArgumentError.value(id, 'id', 'darf nicht leer sein');
    }
    // Als Negation formuliert, damit auch NaN abgelehnt wird.
    if (!(latitude >= -90 && latitude <= 90)) {
      throw ArgumentError.value(latitude, 'latitude');
    }
    if (!(longitude >= -180 && longitude <= 180)) {
      throw ArgumentError.value(longitude, 'longitude');
    }
  }

  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final bool isSelected;

  /// Synthetische Testdaten. Wird in der UI immer sichtbar markiert.
  final bool isDemo;
}
