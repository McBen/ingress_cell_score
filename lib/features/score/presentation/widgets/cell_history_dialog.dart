import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/format/formatters.dart';
import '../../../../core/localization/localization_extension.dart';
import '../../domain/cell_score.dart';
import '../providers.dart';

Future<void> showCellHistoryDialog(BuildContext context, WidgetRef ref) async {
  final repository = await ref.read(scoreRepositoryProvider.future);
  final cell = await repository.selectedCell();
  if (cell == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.noCellSelected)));
    }
    return;
  }

  final cycles = await repository.cyclesFor(cell.id);

  if (!context.mounted) return;

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.cycleHistoryWithCell(cell.name)),
      content: SizedBox(
        width: double.maxFinite,
        child: cycles.isEmpty
            ? Text(context.l10n.noHistoricalCycles)
            : ListView.builder(
                shrinkWrap: true,
                itemCount: cycles.length > 10 ? 10 : cycles.length,
                itemBuilder: (context, index) {
                  final cycle = cycles[index];
                  return FutureBuilder<CellScore?>(
                    future: repository.loadScore(cell.id, cycle),
                    builder: (context, snapshot) {
                      final score = snapshot.data;
                      final enl = score?.reported?.enlightened != null
                          ? formatScore(score!.reported!.enlightened)
                          : '-';
                      final res = score?.reported?.resistance != null
                          ? formatScore(score!.reported!.resistance)
                          : '-';
                      final leader =
                          score?.reported?.leader?.label ??
                          context.l10n.unknown;

                      return ListTile(
                        title: Text(context.l10n.cycle(cycle.id.toString())),
                        subtitle: Text(
                          '${formatDayTime(cycle.startsAt)} – ${formatDayTime(cycle.endsAt)}\n'
                          'ENL: $enl  |  RES: $res  (${context.l10n.winner(leader)})',
                        ),
                        isThreeLine: true,
                        onTap: () {
                          ref
                              .read(selectedCycleIdProvider.notifier)
                              .select(cycle.id);
                          ref.invalidate(dashboardProvider);
                          Navigator.of(context).pop();
                        },
                      );
                    },
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.close),
        ),
      ],
    ),
  );
}
