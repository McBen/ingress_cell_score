import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme.dart';
import '../../../../core/format/formatters.dart';
import '../../domain/cell_score.dart';
import '../../domain/cycle.dart';
import '../../domain/faction.dart';
import 'chart_scale.dart';

/// Verlauf beider Fraktionen über Checkpoint 1 bis 35.
class ScoreChart extends StatelessWidget {
  const ScoreChart({required this.score, super.key});

  final CellScore score;

  @override
  Widget build(BuildContext context) {
    final latest = score.latestCheckpoint;
    if (latest == null) {
      return const SizedBox(
        height: 200,
        child: Center(child: Text('Keine Checkpoints vorhanden.')),
      );
    }

    final highest = score.checkpoints.fold<int>(
      0,
      (max, c) => math.max(max, math.max(c.enlightened, c.resistance)),
    );
    final scale = ChartScale.forMaximum(highest);

    return Column(
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LegendEntry(faction: Faction.enlightened),
            SizedBox(width: 20),
            _LegendEntry(faction: Faction.resistance),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 280,
          child: LineChart(
            LineChartData(
              minX: 1,
              maxX: Cycle.checkpointCount.toDouble(),
              minY: 0,
              maxY: scale.maximum,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: scale.interval,
                getDrawingHorizontalLine: (_) =>
                    const FlLine(color: AppColors.outline, strokeWidth: 1),
              ),
              titlesData: _titles(scale),
              extraLinesData: ExtraLinesData(
                verticalLines: [
                  VerticalLine(
                    x: latest.checkpoint.toDouble(),
                    color: AppColors.accent,
                    strokeWidth: 1,
                    dashArray: [3, 4],
                  ),
                ],
              ),
              lineTouchData: _touch(),
              lineBarsData: [
                _line(Faction.enlightened, latest.checkpoint, isTrend: false),
                _line(Faction.resistance, latest.checkpoint, isTrend: false),
                _line(Faction.enlightened, latest.checkpoint, isTrend: true),
                _line(Faction.resistance, latest.checkpoint, isTrend: true),
              ],
            ),
          ),
        ),
        const Text(
          'Checkpoint',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    );
  }

  List<double?> _calculateTrendSeries(Faction faction, int latest) {
    final values = score.series(faction);
    final points = <(int, double)>[];
    for (var i = 0; i < values.length; i++) {
      if (values[i] case final val?) {
        points.add((i + 1, val.toDouble()));
      }
    }
    if (points.isEmpty) return List.filled(Cycle.checkpointCount, null);

    if (points.length == 1) {
      final v = points.first.$2;
      return List.filled(Cycle.checkpointCount, v);
    }

    double sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0;
    final n = points.length;
    for (final p in points) {
      final x = p.$1.toDouble();
      final y = p.$2;
      sumX += x;
      sumY += y;
      sumXY += x * y;
      sumX2 += x * x;
    }

    final denominator = (n * sumX2 - sumX * sumX);
    double slope;
    double intercept;
    if (denominator.abs() < 1e-9) {
      slope = 0;
      intercept = sumY / n;
    } else {
      slope = (n * sumXY - sumX * sumY) / denominator;
      intercept = (sumY - slope * sumX) / n;
    }

    return [
      for (var cp = 1; cp <= Cycle.checkpointCount; cp++)
        math.max(0.0, slope * cp + intercept),
    ];
  }

  LineChartBarData _line(Faction faction, int latest, {required bool isTrend}) {
    final color = AppColors.of(faction);
    final values = isTrend
        ? _calculateTrendSeries(faction, latest)
        : score.series(faction);
    return LineChartBarData(
      spots: [
        for (var i = 0; i < values.length; i++)
          if (values[i] case final value?)
            FlSpot(i + 1, value.toDouble())
          else
            FlSpot.nullSpot,
      ],
      color: color.withValues(alpha: isTrend ? 0.6 : 1.0),
      barWidth: isTrend ? 1 : 2,
      dashArray: isTrend ? [3, 3] : null,
      dotData: FlDotData(
        show: !isTrend,
        getDotPainter: (spot, percent, bar, index) {
          final isLatest = spot.x.round() == latest;
          return FlDotCirclePainter(
            radius: isLatest ? 5 : 2,
            color: color,
            strokeWidth: isLatest ? 2 : 0,
            strokeColor: Colors.white,
          );
        },
      ),
    );
  }

  FlTitlesData _titles(ChartScale scale) {
    const style = TextStyle(color: AppColors.muted, fontSize: 11);
    return FlTitlesData(
      topTitles: const AxisTitles(),
      rightTitles: const AxisTitles(),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 44,
          interval: scale.interval,
          getTitlesWidget: (value, meta) => SideTitleWidget(
            meta: meta,
            child: Text(formatCompact(value), style: style),
          ),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 26,
          interval: 1,
          getTitlesWidget: (value, meta) {
            final cp = value.round();
            if (cp != 1 && cp % 5 != 0) {
              return const SizedBox.shrink();
            }
            return SideTitleWidget(
              meta: meta,
              child: Text('$cp', style: style),
            );
          },
        ),
      ),
    );
  }

  LineTouchData _touch() {
    return LineTouchData(
      getTouchedSpotIndicator: (barData, spotIndexes) {
        // Trendlinien sind die gestrichelten: keine Hilfslinie, kein Punkt
        if (barData.dashArray != null) {
          return List.filled(spotIndexes.length, null);
        }
        return defaultTouchedIndicators(barData, spotIndexes);
      },
      touchTooltipData: LineTouchTooltipData(
        fitInsideHorizontally: true,
        fitInsideVertically: true,
        maxContentWidth: 180,
        tooltipBorderRadius: BorderRadius.circular(8),
        getTooltipColor: (_) => AppColors.background,
        getTooltipItems: (spots) {
          var isFirst = true;
          return spots.map((spot) {
            // Trendlinien (2 und 3) ausblenden, aber nicht aus der Liste entfernen
            if (spot.barIndex > 1) return null;

            final item = _tooltipItem(spot, isFirst: isFirst);
            isFirst = false;
            return item;
          }).toList();
        },
      ),
    );
  }

  LineTooltipItem _tooltipItem(LineBarSpot spot, {required bool isFirst}) {
    final faction = spot.barIndex == 0
        ? Faction.enlightened
        : Faction.resistance;
    final cp = spot.x.round();
    final header = isFirst
        ? 'CP $cp · ${formatDayTime(score.cycle.checkpointTime(cp))}\n'
        : '';
    return LineTooltipItem(
      '$header${faction.label}: ${formatScore(spot.y.round())}',
      TextStyle(color: AppColors.of(faction), fontSize: 12),
    );
  }
}

class _LegendEntry extends StatelessWidget {
  const _LegendEntry({required this.faction});

  final Faction faction;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('———', style: TextStyle(color: AppColors.of(faction))),
        const SizedBox(width: 6),
        Text(faction.label),
      ],
    );
  }
}
