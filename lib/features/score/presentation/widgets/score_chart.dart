import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme.dart';
import '../../../../core/format/formatters.dart';
import '../../../../core/localization/localization_extension.dart';
import '../../domain/cell_score.dart';
import '../../domain/cycle.dart';
import '../../domain/faction.dart';
import 'chart_scale.dart';

/// Progression of both factions over checkpoints 1 to 35.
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

    final outlineColor = Theme.of(context).colorScheme.outline;
    final mutedColor = Theme.of(context).colorScheme.onSurfaceVariant;
    final tooltipColor = Theme.of(context).colorScheme.surfaceContainerHighest;
    final dotStroke = Theme.of(context).colorScheme.surface;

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
                    FlLine(color: outlineColor, strokeWidth: 1),
              ),
              titlesData: _titles(scale, mutedColor),
              extraLinesData: ExtraLinesData(
                verticalLines: [
                  VerticalLine(
                    x: latest.checkpoint.toDouble(),
                    color: mutedColor,
                    strokeWidth: 1,
                    dashArray: [3, 4],
                  ),
                ],
              ),
              lineTouchData: _touch(context, tooltipColor),
              lineBarsData: [
                _line(
                  context,
                  dotStroke,
                  Faction.enlightened,
                  latest.checkpoint,
                  isTrend: false,
                ),
                _line(
                  context,
                  dotStroke,
                  Faction.resistance,
                  latest.checkpoint,
                  isTrend: false,
                ),
                _line(
                  context,
                  dotStroke,
                  Faction.enlightened,
                  latest.checkpoint,
                  isTrend: true,
                ),
                _line(
                  context,
                  dotStroke,
                  Faction.resistance,
                  latest.checkpoint,
                  isTrend: true,
                ),
              ],
            ),
          ),
        ),
        Text(
          context.l10n.checkpoint,
          style: TextStyle(color: mutedColor, fontSize: 12),
        ),
      ],
    );
  }

  List<double?> _calculateTrendSeries(Faction faction, int latest) {
    final values = score.series(faction).whereType<num>().toList();
    final result = List<double?>.filled(Cycle.checkpointCount, null);
    if (values.isEmpty) return result;

    final recent = values.sublist(math.max(0, values.length - 7))..sort();
    final mid = recent.length ~/ 2;
    final expected = recent.length.isOdd
        ? recent[mid].toDouble()
        : (recent[mid - 1] + recent[mid]) / 2;

    var sum = 0.0;
    for (var i = 0; i < result.length; i++) {
      sum += i < values.length ? values[i] : expected;
      result[i] = sum / (i + 1);
    }
    return result;
  }

  LineChartBarData _line(
    BuildContext context,
    Color dotStroke,
    Faction faction,
    int latest, {
    required bool isTrend,
  }) {
    final color = AppColors.faction(context, faction);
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
            strokeColor: dotStroke,
          );
        },
      ),
    );
  }

  FlTitlesData _titles(ChartScale scale, Color mutedColor) {
    final style = TextStyle(color: mutedColor, fontSize: 11);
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

  LineTouchData _touch(BuildContext context, Color bgColor) {
    return LineTouchData(
      getTouchedSpotIndicator: (barData, spotIndexes) {
        // Trend lines are the dashed ones: no guide line, no point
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
        getTooltipColor: (_) => bgColor,
        getTooltipItems: (spots) {
          var isFirst = true;
          return spots.map((spot) {
            // Hide trend lines (2 and 3), but do not remove them from the list
            if (spot.barIndex > 1) return null;

            final item = _tooltipItem(context, spot, isFirst: isFirst);
            isFirst = false;
            return item;
          }).toList();
        },
      ),
    );
  }

  LineTooltipItem _tooltipItem(
    BuildContext context,
    LineBarSpot spot, {
    required bool isFirst,
  }) {
    final faction = spot.barIndex == 0
        ? Faction.enlightened
        : Faction.resistance;
    final cp = spot.x.round();
    final value = spot.y.round();
    final header = isFirst
        ? 'CP $cp · ${formatDayTime(score.cycle.checkpointTime(cp))}\n'
        : '';
    return LineTooltipItem(
      '$header${faction.label}: ${formatScore(value)}${_delta(faction, cp, value)}',
      TextStyle(color: AppColors.faction(context, faction), fontSize: 12),
    );
  }

  /// Change from the previous checkpoint.
  String _delta(Faction faction, int cp, int value) {
    if (cp == 1) return ''; // no predecessor

    // Index 0 corresponds to CP 1, so the predecessor is at cp - 2.
    final diff = value - score.series(faction)[cp - 2]!.round();
    final sign = diff > 0 ? '+' : (diff < 0 ? '−' : '±');
    return ' ($sign${formatScore(diff.abs())})';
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
        Text(
          '———',
          style: TextStyle(color: AppColors.faction(context, faction)),
        ),
        const SizedBox(width: 6),
        Text(faction.label),
      ],
    );
  }
}
