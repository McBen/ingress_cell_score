import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/format/formatters.dart';
import '../../domain/cell_score.dart';
import '../providers.dart';

Future<void> showCellHistoryDialog(BuildContext context, WidgetRef ref) async {
  final repository = await ref.read(scoreRepositoryProvider.future);
  final cell = await repository.selectedCell();
  if (cell == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Keine Cell ausgewählt.')));
    }
    return;
  }

  final cycles = await repository.cyclesFor(cell.id);

  if (!context.mounted) return;

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Cycle-Historie (${cell.name})'),
      content: SizedBox(
        width: double.maxFinite,
        child: cycles.isEmpty
            ? const Text('Bisher keine historischen Zyklen gespeichert.')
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
                          score?.reported?.leader?.label ?? 'Unbekannt';

                      return ListTile(
                        title: Text('Cycle ${cycle.id}'),
                        subtitle: Text(
                          '${formatDayTime(cycle.startsAt)} – ${formatDayTime(cycle.endsAt)}\n'
                          'ENL: $enl  |  RES: $res  (Gewinner: $leader)',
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
          child: const Text('Schließen'),
        ),
      ],
    ),
  );
}
