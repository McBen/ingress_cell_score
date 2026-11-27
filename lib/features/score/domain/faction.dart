enum Faction {
  enlightened('ENL'),
  resistance('RES');

  const Faction(this.label);

  final String label;
}

/// Ein Wertepaar beider Fraktionen.
class FactionScore {
  FactionScore({required this.enlightened, required this.resistance}) {
    if (enlightened < 0) {
      throw ArgumentError.value(enlightened, 'enlightened');
    }
    if (resistance < 0) {
      throw ArgumentError.value(resistance, 'resistance');
    }
  }

  final int enlightened;
  final int resistance;

  /// Positiv: ENL vorn. Negativ: RES vorn.
  int get difference => enlightened - resistance;

  /// `null` bei Gleichstand.
  Faction? get leader {
    if (difference == 0) {
      return null;
    }
    return difference > 0 ? Faction.enlightened : Faction.resistance;
  }

  int of(Faction faction) =>
      faction == Faction.enlightened ? enlightened : resistance;
}
