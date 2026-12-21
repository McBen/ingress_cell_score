/// An Ingress scoring cell.
///
/// [id] remains a String: S2 cell IDs are unsigned 64-bit values and
/// do not fit losslessly into signed integers.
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
    // Formulated as a negation so that NaN is also rejected.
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

  /// Synthetic test data. Always marked visibly in the UI.
  final bool isDemo;
}
