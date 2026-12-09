/// Ein Scoring-Cycle: 35 Checkpoints im Abstand von 5 Stunden (175 h).
///
/// Die Ausrichtung auf Vielfache von 175 h seit der Unix-Epoche stammt aus
/// IITC-CE `core/code/region_scoreboard.js` (`cycleStartTime`). IITC liest aus
/// der Intel-Antwort keine Cycle-Kennung, deshalb wird sie hier berechnet.
class Cycle {
  const Cycle(this.id);

  /// Der Cycle, in dessen Zeitfenster [time] liegt.
  factory Cycle.containing(DateTime time) =>
      Cycle(time.millisecondsSinceEpoch ~/ duration.inMilliseconds);

  /// Ordnet eine abgerufene Score-Historie einem Cycle zu.
  ///
  /// Direkt nach einem Cycle-Wechsel kann noch die alte Historie geliefert
  /// werden. Liegt [highestCheckpoint] im laufenden Cycle noch in der
  /// Zukunft, gehören die Daten zum vorherigen Cycle. [clockTolerance] fängt
  /// kleine Abweichungen der Geräteuhr ab.
  factory Cycle.forSnapshot({
    required DateTime fetchedAt,
    required int highestCheckpoint,
    Duration clockTolerance = const Duration(minutes: 5),
  }) {
    final current = Cycle.containing(fetchedAt);
    final checkpointTime = current.checkpointTime(highestCheckpoint);
    return checkpointTime.isAfter(fetchedAt.add(clockTolerance))
        ? current.previous
        : current;
  }

  static const checkpointCount = 35;
  static const checkpointInterval = Duration(hours: 5);
  static const duration = Duration(hours: 175);

  /// Fortlaufende Nummer seit der Unix-Epoche.
  final int id;

  DateTime get startsAt => DateTime.fromMillisecondsSinceEpoch(
    id * duration.inMilliseconds,
    isUtc: true,
  );

  /// Gleichzeitig der Zeitpunkt von Checkpoint 35.
  DateTime get endsAt => startsAt.add(duration);

  Cycle get previous => Cycle(id - 1);

  /// Jahr und laufende Nummer des Cycles innerhalb dieses Jahres.
  ///
  /// Die Nummer zählt die 175-h-Cycles seit Jahresbeginn (lokale Zeit, wie
  /// `getFullYear()` / `new Date(year, 0)` in JavaScript). Gleiche Logik wie
  /// `toString()` in IITC (`yyyy.cycle`).
  ({int year, int number}) get yearCycle {
    final start = startsAt.toLocal();
    var year = start.year;

    int cyclesBeforeYear(int y) =>
        DateTime(y).millisecondsSinceEpoch ~/ duration.inMilliseconds;

    var number = id - cyclesBeforeYear(year);
    if (number < 0) {
      year--;
      number = id - cyclesBeforeYear(year);
    }
    return (year: year, number: number);
  }

  /// Anzeigename im Format `yyyy.n`, z. B. `2026.47`.
  String get yearCycleName {
    final c = yearCycle;
    return '${c.year}.${c.number}';
  }

  DateTime checkpointTime(int checkpoint) {
    RangeError.checkValueInInterval(
      checkpoint,
      1,
      checkpointCount,
      'checkpoint',
    );
    return startsAt.add(checkpointInterval * checkpoint);
  }

  /// Anzahl der Checkpoints, deren Zeitpunkt bei [now] erreicht ist.
  int elapsedCheckpoints(DateTime now) {
    final elapsed =
        now.difference(startsAt).inMilliseconds ~/
        checkpointInterval.inMilliseconds;
    return elapsed.clamp(0, checkpointCount);
  }

  /// Ermittelt den nächsten anstehenden Checkpoint und die verbleibende Zeit.
  (int checkpoint, Duration remaining)? nextCheckpoint(DateTime now) {
    for (var cp = 1; cp <= checkpointCount; cp++) {
      final time = checkpointTime(cp);
      if (time.isAfter(now)) {
        return (cp, time.difference(now));
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) => other is Cycle && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Cycle($id)';
}
