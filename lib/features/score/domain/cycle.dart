/// A scoring cycle: 35 checkpoints at intervals of 5 hours (175 h).
///
/// The alignment to multiples of 175 h since the Unix epoch comes from
/// IITC-CE `core/code/region_scoreboard.js` (`cycleStartTime`). IITC does not read
/// a cycle ID from the Intel response, so it is calculated here.
class Cycle {
  const Cycle(this.id);

  /// The cycle in whose time window [time] falls.
  factory Cycle.containing(DateTime time) =>
      Cycle(time.millisecondsSinceEpoch ~/ duration.inMilliseconds);

  /// Associates a fetched score history with a cycle.
  ///
  /// Right after a cycle transition, the old history may still be delivered. (not updated)
  /// If [highestCheckpoint] still lies in the future within the current cycle,
  /// the data belongs to the previous cycle. [clockTolerance] absorbs
  /// minor device clock discrepancies.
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

  /// Sequential number since the Unix epoch.
  final int id;

  DateTime get startsAt => DateTime.fromMillisecondsSinceEpoch(
    id * duration.inMilliseconds,
    isUtc: true,
  );

  /// At the same time, the timestamp of checkpoint 35.
  DateTime get endsAt => startsAt.add(duration);

  Cycle get previous => Cycle(id - 1);

  /// Year and sequential number of the cycle within that year.
  ///
  /// The number counts 175 h cycles since the beginning of the year (local time, like
  /// `getFullYear()` / `new Date(year, 0)` in JavaScript). Same logic as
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

  /// Display name in the format `yyyy.n`, e.g., `2026.47`.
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

  /// Number of checkpoints whose timestamp has been reached at [now].
  int elapsedCheckpoints(DateTime now) {
    final elapsed =
        now.difference(startsAt).inMilliseconds ~/
        checkpointInterval.inMilliseconds;
    return elapsed.clamp(0, checkpointCount);
  }

  /// Determines the next upcoming checkpoint and the remaining time.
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
