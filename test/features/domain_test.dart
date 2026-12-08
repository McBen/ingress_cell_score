import 'package:flutter_test/flutter_test.dart';
import 'package:ingress_cell_score/core/format/formatters.dart';
import 'package:ingress_cell_score/features/auth/domain/intel_session.dart';
import 'package:ingress_cell_score/features/cells/domain/cell.dart';
import 'package:ingress_cell_score/features/score/data/demo_score_data.dart';
import 'package:ingress_cell_score/features/score/domain/cell_score.dart';
import 'package:ingress_cell_score/features/score/domain/cycle.dart';
import 'package:ingress_cell_score/features/score/domain/faction.dart';
import 'package:ingress_cell_score/features/score/domain/score_checkpoint.dart';
import 'package:ingress_cell_score/features/score/presentation/widgets/chart_scale.dart';
import 'package:ingress_cell_score/features/widget_sync/domain/widget_snapshot.dart';

ScoreCheckpoint checkpoint(int number, int enl, int res, {int hour = 0}) =>
    ScoreCheckpoint(
      checkpoint: number,
      enlightened: enl,
      resistance: res,
      recordedAt: DateTime.utc(2026, 1, 1, hour),
    );

void main() {
  group('Score-Berechnung', () {
    test('Differenz und führende Fraktion', () {
      expect(checkpoint(1, 12, 8).difference, 4);
      expect(checkpoint(1, 12, 8).score.leader, Faction.enlightened);
      expect(checkpoint(1, 8, 12).score.leader, Faction.resistance);
      expect(checkpoint(1, 8, 8).score.leader, isNull);
    });

    test('ungültige Werte werden abgelehnt', () {
      expect(() => checkpoint(0, 1, 1), throwsRangeError);
      expect(() => checkpoint(36, 1, 1), throwsRangeError);
      expect(() => checkpoint(1, -1, 1), throwsArgumentError);
      expect(
        () => Cell(id: 'x', name: 'x', latitude: double.nan, longitude: 0),
        throwsArgumentError,
      );
    });

    test('sortiert, entfernt Duplikate und erhält Lücken', () {
      final score = CellScore(
        cell: demoCell(),
        cycle: const Cycle(1),
        updatedAt: DateTime.utc(2026),
        checkpoints: [
          checkpoint(3, 30, 30),
          checkpoint(1, 11, 11, hour: 2),
          checkpoint(1, 10, 10, hour: 1),
        ],
      );

      expect(score.checkpoints.map((c) => c.checkpoint), [1, 3]);
      expect(score.checkpoints.first.enlightened, 11);
      final series = score.series(Faction.enlightened);
      expect(series, hasLength(35));
      expect(series.take(4), [11, null, 30, null]);
      expect(score.reported, isNull);
    });
  });

  group('Cycle', () {
    test('175 Stunden, Checkpoint 35 am Ende', () {
      const cycle = Cycle(2850);
      expect(cycle.endsAt.difference(cycle.startsAt).inHours, 175);
      expect(cycle.checkpointTime(35), cycle.endsAt);
      expect(Cycle.containing(cycle.startsAt), cycle);
      expect(
        Cycle.containing(
          cycle.endsAt.subtract(const Duration(milliseconds: 1)),
        ),
        cycle,
      );
      expect(Cycle.containing(cycle.endsAt).id, 2851);
    });

    test('vergangene Checkpoints', () {
      const cycle = Cycle(2850);
      DateTime after(int hours) => cycle.startsAt.add(Duration(hours: hours));
      expect(cycle.elapsedCheckpoints(after(-1)), 0);
      expect(cycle.elapsedCheckpoints(after(4)), 0);
      expect(cycle.elapsedCheckpoints(after(5)), 1);
      expect(cycle.elapsedCheckpoints(after(500)), 35);
    });

    test('alte Historie nach dem Wechsel landet im alten Cycle', () {
      const cycle = Cycle(2850);
      final justAfterStart = cycle.startsAt.add(const Duration(minutes: 10));
      expect(
        Cycle.forSnapshot(fetchedAt: justAfterStart, highestCheckpoint: 35),
        cycle.previous,
      );
      expect(
        Cycle.forSnapshot(
          fetchedAt: cycle.startsAt.add(const Duration(hours: 11)),
          highestCheckpoint: 2,
        ),
        cycle,
      );
      // Geräteuhr geht drei Minuten nach.
      expect(
        Cycle.forSnapshot(
          fetchedAt: cycle
              .checkpointTime(2)
              .subtract(const Duration(minutes: 3)),
          highestCheckpoint: 2,
        ),
        cycle,
      );
    });
  });

  test('Demo-Daten: 35 Checkpoints, klar als Demo markiert', () {
    final score = demoScore(const Cycle(2850));
    expect(score.checkpoints, hasLength(35));
    expect(score.cell.isDemo, isTrue);
  });

  test('Widget-Snapshot übersteht Kodieren und Dekodieren', () {
    final original = WidgetSnapshot.fromCellScore(
      demoScore(const Cycle(2850), missing: demoGaps),
    );
    final decoded = WidgetSnapshot.decode(original.encode());

    expect(decoded.cellName, original.cellName);
    expect(decoded.history, original.history);
    expect(decoded.reported?.difference, original.reported?.difference);
    expect(decoded.isDemo, isTrue);
    expect(
      () => WidgetSnapshot.decode('{"schemaVersion": 99}'),
      throwsFormatException,
    );
  });

  test('IntelSession gibt keine Zugangsdaten aus', () {
    final session = IntelSession(
      sessionId: 'geheim-session',
      csrfToken: 'geheim-token',
      createdAt: DateTime.utc(2026),
    );
    expect(session.toString(), isNot(contains('geheim')));
  });

  test('Achsenskala liegt über dem Maximum', () {
    for (final highest in [0, 7, 999, 65000, 1234567]) {
      final scale = ChartScale.forMaximum(highest);
      expect(scale.maximum, greaterThan(highest));
      expect(scale.maximum / scale.interval, lessThanOrEqualTo(6));
    }
  });

  test('Zahlenformat', () {
    expect(formatScore(1234567), '1.234.567');
    expect(formatScore(-1000), '-1.000');
    expect(formatCompact(1500), '1,5k');
    expect(formatCompact(20000), '20k');
  });

  test('Nächster Checkpoint und Zeitformat', () {
    const cycle = Cycle(2850);
    final timeBeforeCp1 = cycle.startsAt.add(const Duration(hours: 2));
    final next = cycle.nextCheckpoint(timeBeforeCp1);
    expect(next, isNotNull);
    expect(next!.$1, 1);
    expect(next.$2, const Duration(hours: 3));
    expect(formatTimeUntil(next.$2), '3 Std. 0 Min.');

    final timeBeforeCp1Min = cycle
        .checkpointTime(1)
        .subtract(const Duration(minutes: 15));
    final next1 = cycle.nextCheckpoint(timeBeforeCp1Min);
    expect(next1!.$1, 1);
    expect(next1.$2, const Duration(minutes: 15));
    expect(formatTimeUntil(next1.$2), '15 Min.');
  });
}
