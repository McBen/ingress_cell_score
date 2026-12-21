enum Faction {
  enlightened('ENL'),
  resistance('RES');

  const Faction(this.label);

  final String label;
}

/// A score pair for both factions.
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

  /// Positive: ENL ahead. Negative: RES ahead.
  int get difference => enlightened - resistance;

  /// `null` in case of a tie.
  Faction? get leader {
    if (difference == 0) {
      return null;
    }
    return difference > 0 ? Faction.enlightened : Faction.resistance;
  }

  int of(Faction faction) =>
      faction == Faction.enlightened ? enlightened : resistance;
}
