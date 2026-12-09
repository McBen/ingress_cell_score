import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/format/formatters.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/faction.dart';
import '../presentation/providers.dart';

class CellHistoryPage extends ConsumerStatefulWidget {
  const CellHistoryPage({super.key});

  @override
  ConsumerState<CellHistoryPage> createState() => _CellHistoryPageState();
}

class _CellHistoryPageState extends ConsumerState<CellHistoryPage> {
  List<Cycle> _cycles = [];
  Map<int, CellScore?> _scores = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final repository = await ref.read(scoreRepositoryProvider.future);
    final cell = await repository.selectedCell();
    if (cell == null) {
      setState(() => _isLoading = false);
      return;
    }
    final cycles = await repository.cyclesFor(cell.id);
    final scores = <int, CellScore?>{};
    for (final c in cycles) {
      scores[c.id] = await repository.loadScore(cell.id, c);
    }
    if (mounted) {
      setState(() {
        _cycles = cycles;
        _scores = scores;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Cycle-Historie')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _cycles.isEmpty
          ? const Center(
              child: Text('Bisher keine historischen Zyklen gespeichert.'),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Entwicklung über Zyklen', style: text.titleMedium),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
                    child: SizedBox(
                      height: 220,
                      child: _HistoryChart(cycles: _cycles, scores: _scores),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text('Zyklen-Liste', style: text.titleMedium),
                const SizedBox(height: 8),
                for (final cycle in _cycles) ...[
                  _CycleHistoryCard(
                    cycle: cycle,
                    score: _scores[cycle.id],
                    onTap: () {
                      ref
                          .read(selectedCycleIdProvider.notifier)
                          .select(cycle.id);
                      ref.invalidate(dashboardProvider);
                      Navigator.of(context).pop();
                    },
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
    );
  }
}

class _HistoryChart extends StatelessWidget {
  const _HistoryChart({required this.cycles, required this.scores});

  final List<Cycle> cycles;
  final Map<int, CellScore?> scores;

  @override
  Widget build(BuildContext context) {
    final chronologicalCycles = cycles.reversed.toList();
    if (chronologicalCycles.isEmpty) {
      return const Center(child: Text('Keine Daten für Graph'));
    }

    final enlSpots = <FlSpot>[];
    final resSpots = <FlSpot>[];

    double maxVal = 100000;
    for (int i = 0; i < chronologicalCycles.length; i++) {
      final cycle = chronologicalCycles[i];
      final score = scores[cycle.id];
      final reported = score?.reported;
      if (reported != null) {
        enlSpots.add(FlSpot(i.toDouble(), reported.enlightened.toDouble()));
        resSpots.add(FlSpot(i.toDouble(), reported.resistance.toDouble()));
        if (reported.enlightened > maxVal) {
          maxVal = reported.enlightened.toDouble();
        }
        if (reported.resistance > maxVal) {
          maxVal = reported.resistance.toDouble();
        }
      }
    }

    if (enlSpots.isEmpty && resSpots.isEmpty) {
      return const Center(child: Text('Keine finalen Scores verfügbar'));
    }

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (chronologicalCycles.length - 1).toDouble(),
        minY: 0,
        maxY: maxVal * 1.15,
        borderData: FlBorderData(show: false),
        gridData: const FlGridData(drawVerticalLine: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (v, meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  formatCompact(v),
                  style: const TextStyle(color: AppColors.muted, fontSize: 10),
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              getTitlesWidget: (v, meta) {
                final idx = v.round();
                if (idx >= 0 && idx < chronologicalCycles.length) {
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      'C${chronologicalCycles[idx].yearCycle.number}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 10,
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: enlSpots,
            color: AppColors.of(Faction.enlightened),
            barWidth: 3,
            dotData: const FlDotData(show: true),
          ),
          LineChartBarData(
            spots: resSpots,
            color: AppColors.of(Faction.resistance),
            barWidth: 3,
            dashArray: [5, 5],
            dotData: const FlDotData(show: true),
          ),
        ],
      ),
    );
  }
}

class _CycleHistoryCard extends StatelessWidget {
  const _CycleHistoryCard({
    required this.cycle,
    required this.score,
    required this.onTap,
  });

  final Cycle cycle;
  final CellScore? score;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reported = score?.reported;
    final enl = reported != null ? formatScore(reported.enlightened) : '-';
    final res = reported != null ? formatScore(reported.resistance) : '-';
    final leader = reported?.leader?.label ?? 'Unbekannt';
    final leaderColor = reported?.leader == Faction.enlightened
        ? AppColors.enlightened
        : reported?.leader == Faction.resistance
        ? AppColors.resistance
        : AppColors.muted;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Cycle ${cycle.yearCycleName}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: leaderColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Führend: $leader',
                      style: TextStyle(
                        color: leaderColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${formatDayTime(cycle.startsAt)} – ${formatDayTime(cycle.endsAt)}',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      const Text(
                        'ENL',
                        style: TextStyle(
                          color: AppColors.enlightened,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        enl,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    children: [
                      const Text(
                        'RES',
                        style: TextStyle(
                          color: AppColors.resistance,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        res,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    children: [
                      const Text(
                        'Checkpoints',
                        style: TextStyle(color: AppColors.muted, fontSize: 11),
                      ),
                      Text(
                        '${score?.checkpoints.length ?? 0} / 35',
                        style: const TextStyle(fontSize: 14),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
