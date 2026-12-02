import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../score/presentation/providers.dart';
import '../domain/cell.dart';
import '../domain/cell_coordinate_calculator.dart';

final cellsProvider = FutureProvider<List<Cell>>((ref) async {
  final repository = await ref.watch(scoreRepositoryProvider.future);
  return repository.allCells();
});

class CellSelectionPage extends ConsumerWidget {
  const CellSelectionPage({super.key});

  Future<void> _showAddCellDialog(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cell hinzufügen / wechseln'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Cell-Name (z.B. NR02-GOLF-12)',
                hintText: 'Zellenname eingeben',
              ),
              autofocus: true,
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
            child: const Text('Übernehmen'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final name = nameController.text.trim().toUpperCase();

      if (name.isNotEmpty) {
        try {
          // Calculate latitude and longitude automatically from cell name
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
          ref.invalidate(cellsProvider);
          ref.invalidate(dashboardProvider);
          ref.read(selectedCycleIdProvider.notifier).select(0);
          if (context.mounted) {
            Navigator.of(context).pop();
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Fehler beim Verarbeiten: $e')),
            );
          }
        }
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bitte einen Cell-Namen eingeben.')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cellsAsync = ref.watch(cellsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cell auswählen'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Cell hinzufügen',
            onPressed: () => _showAddCellDialog(context, ref),
          ),
        ],
      ),
      body: cellsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Fehler: $e')),
        data: (cells) => cells.isEmpty
            ? const Center(child: Text('Keine Cells gespeichert.'))
            : ListView.builder(
                itemCount: cells.length,
                itemBuilder: (context, index) {
                  final cell = cells[index];
                  return ListTile(
                    leading: Icon(
                      cell.isSelected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: cell.isSelected
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(cell.name),
                    subtitle: Text(
                      'Lat: ${cell.latitude.toStringAsFixed(2)}, Lng: ${cell.longitude.toStringAsFixed(2)}${cell.isDemo ? ' (Demo)' : ''}',
                    ),
                    trailing: cell.isDemo
                        ? const Chip(label: Text('Demo'))
                        : null,
                    onTap: () async {
                      try {
                        final repository = await ref.read(
                          scoreRepositoryProvider.future,
                        );
                        await repository.selectCell(cell.id);
                        ref.read(selectedCycleIdProvider.notifier).select(0);
                        ref.invalidate(dashboardProvider);
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Fehler beim Auswählen: $e'),
                            ),
                          );
                        }
                      }
                    },
                  );
                },
              ),
      ),
    );
  }
}
