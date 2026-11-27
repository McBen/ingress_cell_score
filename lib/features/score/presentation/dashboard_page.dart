import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/format/formatters.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import 'providers.dart';
import 'widgets/score_chart.dart';
import 'widgets/score_summary.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(dashboardProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ingress Cell Score'),
        actions: [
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
        Text(data.cell.name, style: text.headlineMedium),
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
        Text(
          'Datenstand: ${formatDayTime(score.updatedAt)}',
          style: style,
        ),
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
