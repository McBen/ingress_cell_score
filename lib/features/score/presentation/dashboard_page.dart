import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/format/formatters.dart';
import '../../auth/domain/intel_session.dart';
import '../../auth/presentation/intel_login_page.dart';
import '../../cells/presentation/cell_input_dialog.dart';
import '../../widget_sync/domain/widget_chart_generator.dart';
import '../../widget_sync/domain/widget_snapshot.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/intel_score_service.dart';
import '../domain/score_update_scheduler.dart';
import 'providers.dart';
import 'widgets/cell_history_dialog.dart';
import 'widgets/score_chart.dart';
import 'widgets/score_summary.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  ScoreUpdateScheduler? _scheduler;
  String? _lastAutoSyncedCellId;

  @override
  void initState() {
    super.initState();
    _scheduler = ScoreUpdateScheduler(
      repositoryProvider: () => ref.read(scoreRepositoryProvider.future),
      serviceProvider: () => ref.read(intelScoreServiceProvider),
    );
    _scheduler?.start();
  }

  @override
  void dispose() {
    _scheduler?.stop();
    super.dispose();
  }

  Future<void> _syncWithIntel(BuildContext context, WidgetRef ref) async {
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

    final service = ref.read(intelScoreServiceProvider);

    try {
      final score = await service.fetchCellScore(
        latitude: cell.latitude,
        longitude: cell.longitude,
      );
      await repository.saveScore(score);

      try {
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
        await HomeWidget.updateWidget(androidName: 'CellSmallWidgetProvider');
        await HomeWidget.updateWidget(androidName: 'CellMediumWidgetProvider');
        await HomeWidget.updateWidget(androidName: 'CellLargeWidgetProvider');
      } catch (_) {}

      ref.read(selectedCycleIdProvider.notifier).select(score.cycle.id);
      ref.invalidate(dashboardProvider);
      await ref.read(dashboardProvider.future);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Scores erfolgreich von Intel aktualisiert.'),
          ),
        );
      }
    } on IntelSessionExpiredException {
      if (!context.mounted) return;
      final result = await Navigator.of(context).push<(IntelSession, String)>(
        MaterialPageRoute(builder: (_) => const IntelLoginPage()),
      );
      if (result != null) {
        await ref.read(intelSessionStorageProvider).save(result.$1, result.$2);
        if (!context.mounted) return;
        try {
          final score = await service.fetchCellScore(
            latitude: cell.latitude,
            longitude: cell.longitude,
          );
          await repository.saveScore(score);

          try {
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
            await HomeWidget.updateWidget(
              androidName: 'CellSmallWidgetProvider',
            );
            await HomeWidget.updateWidget(
              androidName: 'CellMediumWidgetProvider',
            );
            await HomeWidget.updateWidget(
              androidName: 'CellLargeWidgetProvider',
            );
          } catch (_) {}

          ref.read(selectedCycleIdProvider.notifier).select(score.cycle.id);
          ref.invalidate(dashboardProvider);
          await ref.read(dashboardProvider.future);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Login erfolgreich & Scores aktualisiert.'),
              ),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Fehler beim Abrufen nach Login: $e')),
            );
          }
        }
      }
    } on IntelException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Intel-Fehler: ${e.runtimeType}')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Fehler: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(dashboardProvider);

    dashboard.whenData((data) {
      if (data != null && data.cell.id != _lastAutoSyncedCellId) {
        final score = data.score;
        final now = DateTime.now();
        final currentCycle = Cycle.containing(now);
        final expectedElapsed = currentCycle.elapsedCheckpoints(now);
        final recordedCount = score?.checkpoints.length ?? 0;

        if (score == null ||
            recordedCount == 0 ||
            (score.cycle == currentCycle && recordedCount < expectedElapsed)) {
          _lastAutoSyncedCellId = data.cell.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _syncWithIntel(context, ref);
            }
          });
        }
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ingress Cell Score'),
        actions: [
          IconButton(
            tooltip: 'Cycle-Historie',
            icon: const Icon(Icons.history),
            onPressed: () => showCellHistoryDialog(context, ref),
          ),
          IconButton(
            tooltip: 'Von Intel aktualisieren',
            icon: const Icon(Icons.cloud_download_outlined),
            onPressed: () => _syncWithIntel(context, ref),
          ),
          IconButton(
            tooltip: 'Neu laden',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(dashboardProvider),
          ),
        ],
      ),
      body: SafeArea(
        child: dashboard.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => _Message(
            text: 'Die lokalen Daten konnten nicht geladen werden.',
            onRetry: () {
              ref.invalidate(scoreRepositoryProvider);
              ref.invalidate(dashboardProvider);
            },
          ),
          data: (data) => data == null
              ? const _Message(text: 'Noch keine Cell ausgewählt.')
              : _DashboardContent(data: data),
        ),
      ),
    );
  }
}

class _DashboardContent extends ConsumerWidget {
  const _DashboardContent({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final score = data.score;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (data.cell.isDemo) ...[
          const _DemoBanner(),
          const SizedBox(height: 12),
        ],
        InkWell(
          onTap: () => showCellInputDialog(context, ref),
          child: Row(
            children: [
              Expanded(child: Text(data.cell.name, style: text.headlineMedium)),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (score == null)
          const Text('Für diese Cell sind noch keine Scores gespeichert.')
        else ...[
          _CyclePicker(cycles: data.cycles, selected: score.cycle),
          const SizedBox(height: 12),
          ScoreSummary(score: score),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
              child: ScoreChart(score: score),
            ),
          ),
          const SizedBox(height: 12),
          _Metadata(score: score),
        ],
      ],
    );
  }
}

class _CyclePicker extends ConsumerWidget {
  const _CyclePicker({required this.cycles, required this.selected});

  final List<Cycle> cycles;
  final Cycle selected;

  static String _label(Cycle c) =>
      '${formatDayTime(c.startsAt)} – ${formatDayTime(c.endsAt)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final cycle in cycles)
          ChoiceChip(
            label: Text(_label(cycle)),
            selected: cycle == selected,
            onSelected: (_) =>
                ref.read(selectedCycleIdProvider.notifier).select(cycle.id),
          ),
      ],
    );
  }
}

class _Metadata extends StatelessWidget {
  const _Metadata({required this.score});

  final CellScore score;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: AppColors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Checkpoints: ${score.checkpoints.length} von '
          '${Cycle.checkpointCount}',
          style: style,
        ),
        Text('Datenstand: ${formatDayTime(score.updatedAt)}', style: style),
      ],
    );
  }
}

class _DemoBanner extends StatelessWidget {
  const _DemoBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.warning),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        children: [
          Icon(Icons.science_outlined, color: AppColors.warning),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'DEMO – synthetische Testdaten, keine Werte aus Ingress Intel.',
              style: TextStyle(color: AppColors.warning),
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: onRetry,
                child: const Text('Erneut versuchen'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
