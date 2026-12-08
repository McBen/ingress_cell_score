import 'package:home_widget/home_widget.dart';

import '../../score/domain/score_repository.dart';
import 'widget_chart_generator.dart';
import 'widget_snapshot.dart';

class WidgetSyncService {
  static Future<void> sync(ScoreRepository repository) async {
    try {
      // 1. Sync global selected cell
      final cell = await repository.selectedCell();
      if (cell != null) {
        final cycles = await repository.cyclesFor(cell.id);
        if (cycles.isNotEmpty) {
          final score = await repository.loadScore(cell.id, cycles.first);
          if (score != null) {
            final snapshot = WidgetSnapshot.fromCellScore(score);
            final chartPath = await WidgetChartGenerator.generate(snapshot);

            await HomeWidget.saveWidgetData<String>(
              'widget_snapshot',
              snapshot.encode(),
            );
            if (chartPath != null) {
              await HomeWidget.saveWidgetData<String>(
                'widget_chart_path',
                chartPath,
              );
            }
          }
        }
      }

      // 2. Sync all configured individual widgets
      final widgetIdsStr = await HomeWidget.getWidgetData<String>(
        'configured_widget_ids',
      );
      if (widgetIdsStr != null && widgetIdsStr.isNotEmpty) {
        final widgetIds = widgetIdsStr
            .split(',')
            .map((e) => int.tryParse(e) ?? 0)
            .where((e) => e != 0);
        for (final widgetId in widgetIds) {
          final cellId = await HomeWidget.getWidgetData<String>(
            'widget_cell_id_$widgetId',
          );
          if (cellId != null && cellId.isNotEmpty) {
            final cycles = await repository.cyclesFor(cellId);
            if (cycles.isNotEmpty) {
              final score = await repository.loadScore(cellId, cycles.first);
              if (score != null) {
                final snapshot = WidgetSnapshot.fromCellScore(score);
                final chartPath = await WidgetChartGenerator.generate(snapshot);

                await HomeWidget.saveWidgetData<String>(
                  'widget_snapshot_$widgetId',
                  snapshot.encode(),
                );
                if (chartPath != null) {
                  await HomeWidget.saveWidgetData<String>(
                    'widget_chart_path_$widgetId',
                    chartPath,
                  );
                }
              }
            }
          }
        }
      }

      await HomeWidget.updateWidget(androidName: 'CellSmallWidgetProvider');
      await HomeWidget.updateWidget(androidName: 'CellMediumWidgetProvider');
      await HomeWidget.updateWidget(androidName: 'CellLargeWidgetProvider');
    } catch (_) {}
  }
}
