import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme.dart';
import '../../../../core/format/formatters.dart';
import '../../domain/cell_score.dart';
import '../../domain/cycle.dart';
import '../../domain/faction.dart';
import 'chart_scale.dart';

/// Verlauf beider Fraktionen über Checkpoint 1 bis 35. Fehlende Checkpoints
/// unterbrechen die Linie.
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
            _LegendEntry(faction: Faction.enlightened, dashed: false),
            SizedBox(width: 20),
            _LegendEntry(faction: Faction.resistance, dashed: true),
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
                _line(Faction.enlightened, latest.checkpoint),
                _line(Faction.resistance, latest.checkpoint, dash: [7, 4]),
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

  LineChartBarData _line(Faction faction, int latest, {List<int>? dash}) {
    final color = AppColors.of(faction);
    final values = score.series(faction);
    return LineChartBarData(
      spots: [
        for (var i = 0; i < values.length; i++)
          if (values[i] case final value?)
            FlSpot(i + 1, value.toDouble())
          else
            FlSpot.nullSpot,
      ],
      color: color,
      barWidth: 2,
      dashArray: dash,
      dotData: FlDotData(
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
      touchTooltipData: LineTouchTooltipData(
        fitInsideHorizontally: true,
        fitInsideVertically: true,
        maxContentWidth: 180,
        tooltipBorderRadius: BorderRadius.circular(8),
        getTooltipColor: (_) => AppColors.background,
        getTooltipItems: (spots) => [
          for (var i = 0; i < spots.length; i++)
            _tooltipItem(spots[i], isFirst: i == 0),
        ],
      ),
    );
  }

  LineTooltipItem _tooltipItem(LineBarSpot spot, {required bool isFirst}) {
    final faction = Faction.values[spot.barIndex];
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
  const _LegendEntry({required this.faction, required this.dashed});

  final Faction faction;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          dashed ? '- - -' : '———',
          style: TextStyle(color: AppColors.of(faction)),
        ),
        const SizedBox(width: 6),
        Text(faction.label),
      ],
    );
  }
}
