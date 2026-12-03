import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../score/presentation/providers.dart';
import '../../widget_sync/domain/widget_sync_service.dart';
import '../domain/cell.dart';
import '../domain/cell_coordinate_calculator.dart';

Future<void> showCellInputDialog(BuildContext context, WidgetRef ref) async {
  final nameController = TextEditingController();

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Ingress Cell auswählen'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Gib den Namen der Ingress Scoring Cell ein (S2 Level 6):',
            style: TextStyle(fontSize: 14),
          ),
          const SizedBox(height: 8),
          const Text(
            'Format: [Fläche][Nr]-[Codeword]-[Nr]\nBeispiel: NR02-GOLF-12',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: 'Cell-Name',
              hintText: 'NR02-GOLF-12',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.characters,
            autofocus: true,
          ),
          const SizedBox(height: 12),
          const Text(
            'Schnellauswahl / Assistent:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ActionChip(
                label: const Text('NR02-GOLF-12'),
                onPressed: () {
                  nameController.text = 'NR02-GOLF-12';
                },
              ),
              ActionChip(
                label: const Text('PA01-AMELIA-00'),
                onPressed: () {
                  nameController.text = 'PA01-AMELIA-00';
                },
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Auswählen'),
        ),
      ],
    ),
  );

  if (confirmed == true) {
    final name = nameController.text.trim().toUpperCase();
    if (name.isNotEmpty) {
      try {
        final coords = CellCoordinateCalculator.calculate(name);
        final repository = await ref.read(scoreRepositoryProvider.future);
        final cell = Cell(
          id: name,
          name: name,
          latitude: coords.latitude,
          longitude: coords.longitude,
        );
        await repository.saveCell(cell);
        await repository.selectCell(cell.id);
        await WidgetSyncService.sync(repository);
        ref.read(selectedCycleIdProvider.notifier).select(null);
        ref.invalidate(dashboardProvider);
        await ref.read(dashboardProvider.future);
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Cell "$name" ausgewählt.')));
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Fehler beim Speichern: $e')));
        }
      }
    }
  }
}
