import 'package:home_widget/home_widget.dart';

import '../../score/domain/score_repository.dart';
import 'widget_chart_generator.dart';
import 'widget_snapshot.dart';

class WidgetSyncService {
  static Future<void> sync(ScoreRepository repository) async {
    try {
      final cell = await repository.selectedCell();
      if (cell == null) return;
      final cycles = await repository.cyclesFor(cell.id);
      if (cycles.isEmpty) return;
      final score = await repository.loadScore(cell.id, cycles.first);
      if (score == null) return;

      final snapshot = WidgetSnapshot.fromCellScore(score);
      final chartPath = await WidgetChartGenerator.generate(snapshot);

      await HomeWidget.saveWidgetData<String>(
        'widget_snapshot',
        snapshot.encode(),
      );
      if (chartPath != null) {
        await HomeWidget.saveWidgetData<String>('widget_chart_path', chartPath);
      }
      await HomeWidget.updateWidget(androidName: 'CellSmallWidgetProvider');
      await HomeWidget.updateWidget(androidName: 'CellMediumWidgetProvider');
      await HomeWidget.updateWidget(androidName: 'CellLargeWidgetProvider');
    } catch (_) {}
  }
}
