import 'dart:async';

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/format/formatters.dart';
import '../../../core/logging/app_log.dart';
import '../../auth/domain/intel_session.dart';
import '../../auth/presentation/intel_login_page.dart';
import '../../cells/presentation/cell_input_dialog.dart';
import '../../widget_sync/domain/widget_sync_service.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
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
      onUpdated: _onScoresUpdated,
      onSessionExpired: _onSessionExpired,
    );
    _scheduler?.start();

    // Die Startseite zeigt immer den aktuellen Cycle; ältere Cycles werden
    // über die Historie gewählt und gelten nur bis zur Rückkehr in die App
    // bzw. bis zum Cycle-Wechsel.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _ensureCurrentCycle();
        _handleWidgetConfig();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureCurrentCycle();
      _handleWidgetConfig();
    });
  }

  static const _widgetChannel = MethodChannel(
    'net.mcben.cellscore/widget_config',
  );
  bool _configuringWidget = false;

  /// A click on a widget's cell name starts the app with that widget's id
  /// (WidgetConfigActivity -> MainActivity). Ask for it on start and on every
  /// resume (a running app receives the new intent just before resuming),
  /// let the user pick the cell for just that widget, then go back to the
  /// home screen.
  Future<void> _handleWidgetConfig() async {
    if (_configuringWidget || !mounted) return;

    int? widgetId;
    try {
      widgetId = await _widgetChannel.invokeMethod<int>('getWidgetId');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
    if (widgetId == null || widgetId <= 0 || !mounted) return;

    _configuringWidget = true;
    try {
      await showCellInputDialog(context, ref, appWidgetId: widgetId);
      // Die Zelle dieses Widgets kann neu sein: fehlende Daten sofort holen.
      unawaited(_scheduler?.checkNow());
    } finally {
      _configuringWidget = false;
      try {
        await _widgetChannel.invokeMethod<void>('finishConfig', {
          'appWidgetId': widgetId,
        });
      } catch (_) {}
    }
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

  /// Menu: log in to Intel again (e.g. after the session expired).
  Future<void> _loginToIntel() async {
    final loggedIn = await runIntelLogin(context, ref);
    if (!loggedIn || !mounted) return;
    // A failed session may have marked this checkpoint as "give up" for the
    // background refresh. Clear that and look for stale cells right away (the
    // normal rule applies: only cells older than the current checkpoint).
    await WidgetSyncService.markRefreshed(-1);
    await _scheduler?.checkNow();
  }

  /// Testphase: speichert das Log (Login- und Request-Zeiten) als Textdatei.
  Future<void> _exportLog() async {
    try {
      final bytes = await AppLog.readAll();
      if (!mounted) return;
      if (bytes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Noch kein Log vorhanden.')),
        );
        return;
      }
      final date = DateTime.now().toIso8601String().substring(0, 10);
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Log speichern',
        fileName: 'cellscore_log_$date.txt',
        bytes: Uint8List.fromList(bytes),
      );
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Log gespeichert.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Log konnte nicht gespeichert werden: $e')),
        );
      }
    }
  }

  /// Deckkraft des Widget-Hintergrunds (alle Widgets). Je nach Hintergrundbild
  /// ist ein halbtransparenter Hintergrund besser lesbar als ein ganz
  /// transparenter, deshalb nicht unter [WidgetSyncService.minOpacity].
  Future<void> _showWidgetOpacity() async {
    var value = (await WidgetSyncService.loadOpacity()).toDouble();
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Widget-Transparenz'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Deckkraft des Hintergrunds: ${value.round()} %'),
              Slider(
                value: value,
                min: WidgetSyncService.minOpacity.toDouble(),
                max: 100,
                divisions: (100 - WidgetSyncService.minOpacity) ~/ 5,
                label: '${value.round()} %',
                onChanged: (v) => setState(() => value = v),
              ),
              Text(
                'Weniger Deckkraft = durchsichtiger. Bei sehr niedrigen '
                'Werten kann der Text auf hellen oder unruhigen '
                'Hintergrundbildern schlecht lesbar sein.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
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
      ),
    );
    if (confirmed == true) {
      await WidgetSyncService.saveOpacity(value.round());
    }
  }

  void _showAbout() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('CellScore'),
        content: const Text(
          'Ingress Cell Analytics\n\n'
          'Zeigt den Verlauf der Cell-Scores aus Ingress Intel, auch als '
          'Homescreen-Widget.\n\n'
          'Inoffizielle App, nicht mit Niantic oder Scopely verbunden.',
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

  /// Der Scheduler ist die einzige Quelle für automatische Abrufe.
  void _onScoresUpdated() {
    if (!mounted) return;
    ref.invalidate(dashboardProvider);
  }

  void _onSessionExpired() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Intel-Anmeldung abgelaufen.'),
        action: SnackBarAction(label: 'Intel-Login', onPressed: _loginToIntel),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(dashboardProvider);
    final hasSessionAsync = ref.watch(hasIntelSessionProvider);
    final hasSession = hasSessionAsync.asData?.value ?? false;

    // Neue Cell gewählt (auch die erste): sofort prüfen, ob Daten fehlen. Der
    // Scheduler holt nur Cells, die älter als der aktuelle Checkpoint sind.
    ref.listen(dashboardProvider, (previous, next) {
      if (previous == null || !previous.hasValue) return; // erster Ladevorgang
      final oldId = previous.value?.cell.id;
      final newId = next.value?.cell.id;
      if (newId != null && newId != oldId) {
        _scheduler?.checkNow();
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('CellScore'),
        actions: [
          PopupMenuButton<_MenuAction>(
            tooltip: 'Menü',
            onSelected: (action) {
              switch (action) {
                case _MenuAction.intelLogin:
                  _loginToIntel();
                case _MenuAction.widgetOpacity:
                  _showWidgetOpacity();
                case _MenuAction.exportLog:
                  _exportLog();
                case _MenuAction.about:
                  _showAbout();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _MenuAction.intelLogin,
                child: Text('Intel-Login'),
              ),
              PopupMenuItem(
                value: _MenuAction.widgetOpacity,
                child: Text('Widget-Transparenz'),
              ),
              PopupMenuItem(
                value: _MenuAction.exportLog,
                child: Text('Log exportieren'),
              ),
              PopupMenuItem(value: _MenuAction.about, child: Text('Über')),
            ],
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
              : _DashboardContent(
                  data: data,
                  hasSession: hasSession,
                  onLogin: _loginToIntel,
                ),
        ),
      ),
    );
  }
}

class _DashboardContent extends ConsumerWidget {
  const _DashboardContent({
    required this.data,
    required this.hasSession,
    required this.onLogin,
  });

  final DashboardData data;
  final bool hasSession;
  final Future<void> Function() onLogin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final score = data.score;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!hasSession) ...[
          _LoginRequiredBanner(onLogin: onLogin),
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

enum _MenuAction { intelLogin, widgetOpacity, exportLog, about }

/// Opens the Intel login and stores the new session. Returns `true` if the
/// user logged in.
Future<bool> runIntelLogin(BuildContext context, WidgetRef ref) async {
  final result = await Navigator.of(context).push<(IntelSession, String)>(
    MaterialPageRoute(builder: (_) => const IntelLoginPage()),
  );
  if (result == null) return false;

  await ref.read(intelSessionStorageProvider).save(result.$1, result.$2);
  ref.invalidate(hasIntelSessionProvider);
  ref.invalidate(dashboardProvider);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Erfolgreich bei Intel eingeloggt.')),
    );
  }
  return true;
}

class _LoginRequiredBanner extends ConsumerWidget {
  const _LoginRequiredBanner({required this.onLogin});

  final Future<void> Function() onLogin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.warningOf(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lock_outline, color: AppColors.warningOf(context)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Keine Intel-Anmeldedaten',
                    style: TextStyle(
                      color: AppColors.warningOf(context),
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Um Cell-Scores von Ingress Intel abzurufen, ist eine Anmeldung erforderlich.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onLogin,
              icon: const Icon(Icons.login),
              label: const Text('Bei Intel einloggen'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CycleHeader extends ConsumerWidget {
  const _CycleHeader({required this.cycle});

  final Cycle cycle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentCycle = Cycle.containing(DateTime.now());
    final isCurrent = cycle == currentCycle;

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
                  color: isCurrent
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : AppColors.warningOf(context),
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
        // Nur sichtbar, wenn ein vergangener Cycle angezeigt wird.
        if (!isCurrent) ...[
          FilledButton.tonalIcon(
            onPressed: () => ref
                .read(selectedCycleIdProvider.notifier)
                .select(currentCycle.id),
            icon: const Icon(Icons.update),
            label: const Text('Aktuell'),
          ),
          const SizedBox(width: 8),
        ],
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

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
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
          Text('Cycle beendet', style: style),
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
        border: Border.all(color: AppColors.warningOf(context)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.science_outlined, color: AppColors.warningOf(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'DEMO – synthetische Testdaten, keine Werte aus Ingress Intel.',
              style: TextStyle(color: AppColors.warningOf(context)),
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
