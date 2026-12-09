import 'dart:async';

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
import 'cell_history_page.dart';
import 'providers.dart';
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
  Timer? _cycleTimer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _scheduler = ScoreUpdateScheduler(
      repositoryProvider: () => ref.read(scoreRepositoryProvider.future),
      serviceProvider: () => ref.read(intelScoreServiceProvider),
      sessionStorageProvider: () =>
          ref.read(intelSessionStorageProvider).load(),
    );
    _scheduler?.start();

    // Die Startseite zeigt immer den aktuellen Cycle; ältere Cycles werden
    // über die Historie gewählt und gelten nur bis zur Rückkehr in die App
    // bzw. bis zum Cycle-Wechsel.
    _lifecycle = AppLifecycleListener(onResume: _ensureCurrentCycle);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureCurrentCycle());
  }

  @override
  void dispose() {
    _scheduler?.stop();
    _cycleTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _ensureCurrentCycle() {
    if (!mounted) return;
    final current = Cycle.containing(DateTime.now());
    ref.read(selectedCycleIdProvider.notifier).select(current.id);

    // Beim nächsten Cycle-Wechsel erneut umschalten.
    _cycleTimer?.cancel();
    _cycleTimer = Timer(
      current.endsAt.difference(DateTime.now()) + const Duration(seconds: 1),
      _ensureCurrentCycle,
    );
  }

  Future<void> _syncWithIntel(BuildContext context, WidgetRef ref) async {
    final hasSession = ref.read(hasIntelSessionProvider).asData?.value ?? false;
    if (!hasSession) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Keine Login-Daten vorhanden. Bitte bei Intel einloggen.',
            ),
          ),
        );
      }
      return;
    }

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
    } on IntelSessionExpiredException {
      if (!context.mounted) return;
      final result = await Navigator.of(context).push<(IntelSession, String)>(
        MaterialPageRoute(builder: (_) => const IntelLoginPage()),
      );
      if (result != null) {
        await ref.read(intelSessionStorageProvider).save(result.$1, result.$2);
        ref.invalidate(hasIntelSessionProvider);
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
    final hasSessionAsync = ref.watch(hasIntelSessionProvider);
    final hasSession = hasSessionAsync.asData?.value ?? false;

    dashboard.whenData((data) {
      if (hasSession && data != null && data.cell.id != _lastAutoSyncedCellId) {
        final score = data.score;
        final now = DateTime.now();
        final currentCycle = Cycle.containing(now);

        // Nur abrufen, wenn der letzte Abruf den aktuellen Checkpoint
        // (Unixzeit / 5 h) noch nicht enthält.
        if (score == null ||
            (score.cycle == currentCycle &&
                ScoreUpdateScheduler.checkpointIndex(score.updatedAt) <
                    ScoreUpdateScheduler.checkpointIndex(now))) {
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
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const CellHistoryPage())),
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
              : _DashboardContent(data: data, hasSession: hasSession),
        ),
      ),
    );
  }
}

class _DashboardContent extends ConsumerWidget {
  const _DashboardContent({required this.data, required this.hasSession});

  final DashboardData data;
  final bool hasSession;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final score = data.score;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!hasSession) ...[
          const _LoginRequiredBanner(),
          const SizedBox(height: 16),
        ],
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
        _CycleHeader(cycle: score?.cycle ?? Cycle.containing(DateTime.now())),
        const SizedBox(height: 12),
        if (score == null)
          const Text('Für diese Cell sind noch keine Scores gespeichert.')
        else ...[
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

class _LoginRequiredBanner extends ConsumerWidget {
  const _LoginRequiredBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.warning),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.lock_outline, color: AppColors.warning),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Keine Intel-Anmeldedaten',
                    style: TextStyle(
                      color: AppColors.warning,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Um Cell-Scores von Ingress Intel abzurufen, ist eine Anmeldung erforderlich.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () async {
                final result = await Navigator.of(context)
                    .push<(IntelSession, String)>(
                      MaterialPageRoute(builder: (_) => const IntelLoginPage()),
                    );
                if (result != null) {
                  await ref
                      .read(intelSessionStorageProvider)
                      .save(result.$1, result.$2);
                  ref.invalidate(hasIntelSessionProvider);
                  ref.invalidate(dashboardProvider);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Erfolgreich bei Intel eingeloggt.'),
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Icons.login),
              label: const Text('Bei Intel einloggen'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CycleHeader extends StatelessWidget {
  const _CycleHeader({required this.cycle});

  final Cycle cycle;

  @override
  Widget build(BuildContext context) {
    final isCurrent = cycle == Cycle.containing(DateTime.now());

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isCurrent
                    ? 'Aktueller Cycle ${cycle.yearCycleName}'
                    : 'Cycle ${cycle.yearCycleName} (vergangen)',
                style: TextStyle(
                  color: isCurrent ? AppColors.muted : AppColors.warning,
                  fontSize: 12,
                ),
              ),
              Text(
                '${formatDayTime(cycle.startsAt)} – '
                '${formatDayTime(cycle.endsAt)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const CellHistoryPage())),
          icon: const Icon(Icons.history),
          label: const Text('Historie'),
        ),
      ],
    );
  }
}

class _Metadata extends StatefulWidget {
  const _Metadata({required this.score});

  final CellScore score;

  @override
  State<_Metadata> createState() => _MetadataState();
}

class _MetadataState extends State<_Metadata> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Nach dem Zurückkehren in die App sofort neu rechnen
    _lifecycle = AppLifecycleListener(onResume: _tick);
    _scheduleNextUpdate();
  }

  @override
  void didUpdateWidget(_Metadata oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleNextUpdate(); // z. B. anderer Cycle ausgewählt
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    _scheduleNextUpdate();
  }

  void _scheduleNextUpdate() {
    _timer?.cancel();
    final next = widget.score.cycle.nextCheckpoint(DateTime.now());
    if (next == null) return;

    const minute = Duration.microsecondsPerMinute;
    _timer = Timer(
      Duration(microseconds: next.$2.inMicroseconds % minute) +
          const Duration(milliseconds: 50),
      _tick,
    );
  }

  String _countdown(Duration d) {
    // Aufrunden: 4:59:30 wird als "5 h 0 min" angezeigt
    final total = (d.inSeconds / 60).ceil();
    final h = total ~/ 60;
    final m = total % 60;
    return h > 0 ? '$h h $m min' : '$m min';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: AppColors.muted);
    final now = DateTime.now();
    final next = widget.score.cycle.nextCheckpoint(now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Checkpoints: ${widget.score.checkpoints.length} von '
          '${Cycle.checkpointCount}',
          style: style,
        ),
        if (next != null)
          Text(
            'Nächster Checkpoint (CP ${next.$1}): in ${formatTimeUntil(next.$2)}',
            style: style,
          )
        else
          const Text('Cycle beendet', style: style),
        Text(
          'Datenstand: ${formatDayTime(widget.score.updatedAt)}',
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
