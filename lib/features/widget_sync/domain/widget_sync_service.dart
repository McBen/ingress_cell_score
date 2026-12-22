import 'package:home_widget/home_widget.dart';

import '../../../l10n/app_localizations.dart';
import '../../score/domain/score_repository.dart';
import 'widget_chart_generator.dart';
import 'widget_snapshot.dart';

class WidgetSyncService {
  static const _idsKey = 'configured_widget_ids';

  /// Checkpoint index (unix time / 5 h) up to which all widget cells are up to
  /// date. Read by the native WidgetRefresh to decide whether it has to ask for
  /// a background refresh. Stored as String on purpose (no Int/Long mix-ups).
  static const refreshedKey = 'last_refresh_ok_checkpoint';

  static const appVisibleKey = 'app_visible_until';

  /// Option "Cycle-Abschluss sichern": one extra request at a random time in
  /// the last 5 hours of every cycle (see WidgetRefresh.kt), also while the
  /// app is closed and the device locked.
  static const captureCycleEndKey = 'capture_cycle_end';
  static const finalDoneKey = 'final_fetch_done_cycle';

  static Future<bool> loadCaptureCycleEnd() async {
    try {
      return await HomeWidget.getWidgetData<String>(captureCycleEndKey) == '1';
    } catch (_) {
      return false;
    }
  }

  static Future<void> saveCaptureCycleEnd(bool enabled) async {
    try {
      await HomeWidget.saveWidgetData<String>(
        captureCycleEndKey,
        enabled ? '1' : '0',
      );
    } catch (_) {}
    await scheduleFinalFetch();
  }

  static const chartClickKey = 'widget_chart_click';

  static Future<bool> loadChartClick() async {
    try {
      return await HomeWidget.getWidgetData<String>(chartClickKey) != '0';
    } catch (_) {
      return true;
    }
  }

  static Future<void> saveChartClick(bool enabled) async {
    try {
      await HomeWidget.saveWidgetData<String>(
        chartClickKey,
        enabled ? '1' : '0',
      );
      await HomeWidget.updateWidget(androidName: 'CellScoreWidgetProvider');
    } catch (_) {}
  }

  static Future<void> saveLocalizedLabels(AppLocalizations l10n) async {
    try {
      await HomeWidget.saveWidgetData<String>(
        'label_next_cp',
        l10n.widgetNextCp,
      );
      await HomeWidget.saveWidgetData<String>(
        'label_cycle_end',
        l10n.widgetCycleEnd,
      );
      await HomeWidget.saveWidgetData<String>(
        'label_checkpoint',
        l10n.widgetCheckpointLabel,
      );
      await HomeWidget.saveWidgetData<String>('label_tie', l10n.tie);
      await HomeWidget.saveWidgetData<String>(
        'label_diff',
        l10n.widgetDiffDefault,
      );
      await HomeWidget.saveWidgetData<String>(
        'label_outdated',
        l10n.widgetOutdatedLabel,
      );
      await HomeWidget.saveWidgetData<String>(
        'label_cp_format',
        l10n.widgetCpFormat,
      );
    } catch (_) {}
  }

  /// Asks the native side to (re)plan or cancel its alarm. The receiver
  /// treats this "update" broadcast as a request to call ensureFinalScheduled.
  static Future<void> scheduleFinalFetch() async {
    try {
      await HomeWidget.updateWidget(androidName: 'WidgetRefreshReceiver');
    } catch (_) {}
  }

  /// Written by the background refresh when the extra request is finished.
  static Future<void> markFinalFetchDone(int cycleId) async {
    try {
      await HomeWidget.saveWidgetData<String>(finalDoneKey, '$cycleId');
    } catch (_) {}
  }

  /// Background opacity of all widgets in percent (String, read by the provider).
  static const opacityKey = 'widget_opacity';
  static const defaultOpacity = 85;
  static const minOpacity = 20;

  static Future<int> loadOpacity() async {
    try {
      final raw = await HomeWidget.getWidgetData<String>(opacityKey);
      final value = int.tryParse(raw ?? '');
      if (value != null) return value.clamp(minOpacity, 100);
    } catch (_) {}
    return defaultOpacity;
  }

  /// Stores the opacity and redraws all widgets.
  static Future<void> saveOpacity(int percent) async {
    try {
      await HomeWidget.saveWidgetData<String>(
        opacityKey,
        '${percent.clamp(minOpacity, 100)}',
      );
      await HomeWidget.updateWidget(androidName: 'CellScoreWidgetProvider');
    } catch (_) {}
  }

  /// Heartbeat for the native side: while the app is in the foreground it
  /// fetches by itself, so the background refresh must not send a second
  /// request. The value expires on its own if the app is killed.
  static Future<void> markAppVisible(
    bool visible, {
    Duration validFor = const Duration(seconds: 150),
  }) async {
    try {
      final until = visible
          ? DateTime.now().add(validFor).millisecondsSinceEpoch
          : 0;
      await HomeWidget.saveWidgetData<String>(appVisibleKey, '$until');
    } catch (_) {}
  }

  static Future<void> markRefreshed(int checkpointIndex) async {
    try {
      await HomeWidget.saveWidgetData<String>(refreshedKey, '$checkpointIndex');
    } catch (_) {}
  }

  /// Ids of all placed widgets (comma separated list, also kept up to date
  /// by the Android provider).
  static Future<Set<int>> configuredWidgetIds() async {
    final raw = await HomeWidget.getWidgetData<String>(_idsKey);
    if (raw == null || raw.isEmpty) return <int>{};
    return raw
        .split(',')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .where((e) => e != 0)
        .toSet();
  }

  /// The cell a single widget is assigned to, or null if none yet.
  static Future<String?> cellOfWidget(int widgetId) async {
    final cell = await HomeWidget.getWidgetData<String>(
      'widget_cell_id_$widgetId',
    );
    return (cell == null || cell.isEmpty) ? null : cell;
  }

  /// Distinct cells shown by all placed widgets.
  static Future<Set<String>> widgetCellIds() async {
    final cells = <String>{};
    for (final id in await configuredWidgetIds()) {
      final cell = await cellOfWidget(id);
      if (cell != null) cells.add(cell);
    }
    return cells;
  }

  /// Assigns [cellId] to one widget and makes sure it gets synced.
  static Future<void> assignCell(int widgetId, String cellId) async {
    await HomeWidget.saveWidgetData<String>('widget_cell_id_$widgetId', cellId);
    final ids = await configuredWidgetIds()
      ..add(widgetId);
    await HomeWidget.saveWidgetData<String>(_idsKey, ids.join(','));
  }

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
                final chartPath = await WidgetChartGenerator.generate(
                  snapshot,
                  key: '$widgetId',
                );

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

      await HomeWidget.updateWidget(androidName: 'CellScoreWidgetProvider');
    } catch (_) {}
  }
}
