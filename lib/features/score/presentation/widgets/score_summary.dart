import 'package:material_ui/material_ui.dart';

import '../../../../app/theme.dart';
import '../../../../core/format/formatters.dart';
import '../../../../core/localization/localization_extension.dart';
import '../../domain/cell_score.dart';
import '../../domain/faction.dart';

class ScoreSummary extends StatelessWidget {
  const ScoreSummary({
    required this.score,
    this.onScoresTap,
    this.onLeadTap,
    super.key,
  });

  final CellScore score;

  /// Called when one of the faction score cards is tapped.
  final VoidCallback? onScoresTap;

  /// Called when the status line ("X leads by ...") is tapped.
  final VoidCallback? onLeadTap;

  @override
  Widget build(BuildContext context) {
    final reported = score.reported;
    final leader = reported?.leader;

    final String status;
    if (reported == null) {
      status = context.l10n.noTotalScoreReported;
    } else if (leader == null) {
      status = context.l10n.tie;
    } else {
      status = context.l10n.factionLeadsBy(
        leader.label,
        formatScore(reported.difference.abs()),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final faction in Faction.values) ...[
              if (faction != Faction.values.first) const SizedBox(width: 12),
              Expanded(
                child: _FactionCard(
                  faction: faction,
                  value: reported?.of(faction),
                  onTap: onScoresTap,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onLeadTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                status,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: leader == null
                      ? null
                      : AppColors.faction(context, leader),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FactionCard extends StatelessWidget {
  const _FactionCard({
    required this.faction,
    required this.value,
    this.onTap,
  });

  final Faction faction;
  final int? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.faction(context, faction);
    final amount = value;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                faction.label,
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  amount == null ? '–' : formatScore(amount),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}