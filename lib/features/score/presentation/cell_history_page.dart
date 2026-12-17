import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/format/formatters.dart';
import '../../widget_sync/domain/widget_sync_service.dart';
import '../domain/cell_archive.dart';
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
  bool _busy = false;

  /// Importdateien sind klein (einige hundert KB); alles darüber ist falsch.
  static const _maxImportBytes = 20 * 1024 * 1024;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Speichert alle Cycles der ausgewählten Cell als JSON-Datei.
  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final repository = await ref.read(scoreRepositoryProvider.future);
      final cell = await repository.selectedCell();
      if (cell == null) {
        _showMessage('Keine Cell ausgewählt.');
        return;
      }
      if (cell.isDemo) {
        _showMessage('Die Demo-Zelle lässt sich nicht exportieren.');
        return;
      }

      final result = await CellArchive(repository).export(cell);
      if (result.cycles == 0) {
        _showMessage('Für diese Cell sind noch keine Daten gespeichert.');
        return;
      }

      final safeName = cell.name.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final date = DateTime.now().toIso8601String().substring(0, 10);
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Export speichern',
        fileName: 'cellscore_${safeName}_$date.json',
        bytes: Uint8List.fromList(utf8.encode(result.json)),
      );
      if (saved != null) {
        _showMessage(
          'Exportiert: ${result.cycles} Cycles, '
          '${result.checkpoints} Checkpoints.',
        );
      }
    } catch (e) {
      _showMessage('Export fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Liest eine Exportdatei und führt sie nach Rückfrage mit den lokalen
  /// Daten der ausgewählten Cell zusammen.
  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final repository = await ref.read(scoreRepositoryProvider.future);
      final cell = await repository.selectedCell();
      if (cell == null) {
        _showMessage('Keine Cell ausgewählt.');
        return;
      }
      if (cell.isDemo) {
        _showMessage('In die Demo-Zelle lässt sich nichts importieren.');
        return;
      }

      final files = await FilePicker.pickFiles(
        dialogTitle: 'Exportdatei auswählen',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (files.isEmpty) return;

      final bytes = await files.first.readAsBytes();
      if (bytes.length > _maxImportBytes) {
        _showMessage('Die Datei ist zu groß.');
        return;
      }
      var text = utf8.decode(bytes);
      if (text.startsWith('﻿')) text = text.substring(1);

      final archive = CellArchive(repository);
      final plan = await archive.planImport(cell, text);
      if (!plan.hasChanges) {
        _showMessage('Die Datei enthält nichts Neues.');
        return;
      }
      if (!mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Daten importieren'),
          content: Text(
            'In "${cell.name}" zusammenführen:\n\n'
            '• ${plan.newCycles} neue Cycles\n'
            '• ${plan.extendedCycles} Cycles ergänzt\n'
            '• ${plan.unchangedCycles} unverändert\n'
            '• ${plan.addedCheckpoints} neue Checkpoints\n\n'
            'Vorhandene Daten werden nicht gelöscht.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Importieren'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      await archive.applyImport(plan);
      await WidgetSyncService.sync(repository);
      ref.invalidate(dashboardProvider);
      await _loadHistory();
      _showMessage('Import abgeschlossen.');
    } on ArchiveFormatException catch (e) {
      _showMessage(e.message);
    } on FormatException {
      _showMessage('Die Datei ist keine gültige Textdatei.');
    } catch (e) {
      _showMessage('Import fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
      appBar: AppBar(
        title: const Text('Cycle-Historie'),
        actions: [
          IconButton(
            tooltip: 'Daten exportieren',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: _busy ? null : _export,
          ),
          IconButton(
            tooltip: 'Daten importieren',
            icon: const Icon(Icons.file_upload_outlined),
            onPressed: _busy ? null : _import,
          ),
        ],
      ),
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
    final mutedColor = Theme.of(context).colorScheme.onSurfaceVariant;
    final gridColor = Theme.of(context).colorScheme.outline;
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
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: gridColor, strokeWidth: 1),
        ),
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
                  style: TextStyle(color: mutedColor, fontSize: 10),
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
                      style: TextStyle(color: mutedColor, fontSize: 10),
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
            color: AppColors.faction(context, Faction.enlightened),
            barWidth: 3,
            dotData: const FlDotData(show: true),
          ),
          LineChartBarData(
            spots: resSpots,
            color: AppColors.faction(context, Faction.resistance),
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
        ? AppColors.faction(context, Faction.enlightened)
        : reported?.leader == Faction.resistance
        ? AppColors.faction(context, Faction.resistance)
        : Theme.of(context).colorScheme.onSurfaceVariant;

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
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      Text(
                        'ENL',
                        style: TextStyle(
                          color: AppColors.faction(
                            context,
                            Faction.enlightened,
                          ),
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
                      Text(
                        'RES',
                        style: TextStyle(
                          color: AppColors.faction(context, Faction.resistance),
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
                      Text(
                        'Checkpoints',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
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
