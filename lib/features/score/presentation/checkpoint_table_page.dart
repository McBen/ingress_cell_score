import 'dart:ui' show FontFeature;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/format/formatters.dart';
import '../../../core/localization/localization_extension.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/faction.dart';
import '../domain/score_checkpoint.dart';

/// The data of the chart as a table: exact values and the change to the
/// previous checkpoint, newest first.
class CheckpointTablePage extends StatelessWidget {
  const CheckpointTablePage({required this.score, super.key});

  final CellScore score;

  @override
  Widget build(BuildContext context) {
    final checkpoints = score.checkpoints;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.checkpointTableTitle)),
      body: checkpoints.isEmpty
          ? Center(child: Text(context.l10n.noCheckpointsStored))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  score.cell.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  context.l10n.cycleWithName(score.cycle.yearCycleName),
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                _HeaderRow(muted: muted),
                const Divider(height: 1),
                for (var i = checkpoints.length - 1; i >= 0; i--)
                  _CheckpointRow(
                    cycle: score.cycle,
                    checkpoint: checkpoints[i],
                    previous: i > 0 ? checkpoints[i - 1] : null,
                  ),
              ],
            ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.muted});

  final Color muted;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: muted, fontSize: 12);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text(context.l10n.checkpointColumn, style: style)),
          for (final faction in Faction.values)
            Expanded(
              flex: 5,
              child: Text(
                faction.label,
                textAlign: TextAlign.end,
                style: style.copyWith(
                  color: AppColors.faction(context, faction),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CheckpointRow extends StatelessWidget {
  const _CheckpointRow({
    required this.cycle,
    required this.checkpoint,
    required this.previous,
  });

  final Cycle cycle;
  final ScoreCheckpoint checkpoint;
  final ScoreCheckpoint? previous;

  static const _numbers = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );

  String _delta(int change) =>
      '${change > 0 ? '+' : change < 0 ? '−' : '±'}${formatScore(change.abs())}';

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CP ${checkpoint.checkpoint}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      formatDayTime(cycle.checkpointTime(checkpoint.checkpoint)),
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              for (final faction in Faction.values)
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatScore(checkpoint.score.of(faction)),
                        style: _numbers.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (previous != null)
                        Text(
                          '(${_delta(checkpoint.score.of(faction) - previous!.score.of(faction))})',
                          style: _numbers.copyWith(color: muted, fontSize: 11),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}
