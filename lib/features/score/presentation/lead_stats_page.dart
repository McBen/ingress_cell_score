import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/format/formatters.dart';
import '../../../core/localization/localization_extension.dart';
import '../domain/cell_score.dart';
import '../domain/faction.dart';
import '../domain/score_stats.dart';

/// Who leads, and what the other side would need to turn it around.
class LeadStatsPage extends StatelessWidget {
  const LeadStatsPage({required this.score, super.key});

  final CellScore score;

  @override
  Widget build(BuildContext context) {
    final stats = ScoreStats.from(score);
    final l10n = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final leader = stats.leader;
    final trailing = stats.trailing;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.leadStatsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Headline
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                leader == null
                    ? l10n.statsTie
                    : l10n.statsLeadsBy(leader.label, formatScore(stats.lead)),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: leader == null
                      ? null
                      : AppColors.faction(context, leader),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // What the trailing faction needs
          if (leader != null && trailing != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (stats.left <= 0 || stats.neededPerCheckpoint == null)
                      Text(l10n.statsCycleComplete)
                    else ...[
                      Text(
                        l10n.statsNeedsToWin(
                          trailing.label,
                          formatScore(stats.lead),
                        ),
                        style: TextStyle(
                          color: AppColors.faction(context, trailing),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.statsPerCheckpoint(
                          formatScore(stats.neededPerCheckpoint!.round()),
                          stats.left,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.statsNeededLevel(
                          formatScore(stats.neededLevel!.round()),
                          leader.label,
                          formatScore(stats.recent[leader]!.round()),
                        ),
                        style: TextStyle(color: muted),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),

          // Numbers per faction
          if (stats.hasData)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.statsPerCheckpointTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _StatsRow(
                      label: '',
                      values: [
                        for (final f in Faction.values) f.label,
                      ],
                      colors: [
                        for (final f in Faction.values)
                          AppColors.faction(context, f),
                      ],
                      bold: true,
                    ),
                    _StatsRow(
                      label: l10n.statsAverage,
                      values: [
                        for (final f in Faction.values)
                          formatScore(stats.average[f]!.round()),
                      ],
                    ),
                    _StatsRow(
                      label: l10n.statsRecent,
                      values: [
                        for (final f in Faction.values)
                          formatScore(stats.recent[f]!.round()),
                      ],
                    ),
                    _StatsRow(
                      label: l10n.statsProjectedFinal,
                      values: [
                        for (final f in Faction.values)
                          formatScore(stats.projectedFinal[f]!),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      stats.projectedLeader == null
                          ? l10n.statsProjectionTie
                          : l10n.statsProjection(
                              stats.projectedLeader!.label,
                              formatScore(stats.projectedMargin),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(l10n.statsNote, style: TextStyle(color: muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.label,
    required this.values,
    this.colors,
    this.bold = false,
  });

  final String label;
  final List<String> values;
  final List<Color>? colors;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(label, style: TextStyle(color: muted, fontSize: 12)),
          ),
          for (var i = 0; i < values.length; i++)
            Expanded(
              flex: 4,
              child: Text(
                values[i],
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: colors?[i],
                  fontWeight: bold ? FontWeight.bold : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
