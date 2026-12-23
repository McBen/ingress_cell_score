import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../core/format/formatters.dart';
import '../../../core/localization/localization_extension.dart';
import '../../../core/logging/app_log.dart';
import '../../auth/domain/intel_session.dart';
import '../../auth/presentation/intel_login_page.dart';
import '../../cells/domain/cell.dart';
import '../../cells/domain/cell_coordinate_calculator.dart';
import '../../cells/presentation/cell_input_dialog.dart';
import '../../widget_sync/domain/widget_sync_service.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/score_update_scheduler.dart';
import 'cell_history_page.dart';
import 'checkpoint_table_page.dart';
import 'checkpoint_times_page.dart';
import 'lead_stats_page.dart';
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
  bool _captureCycleEnd = false;
  bool _chartClick = true;
  StreamSubscription<Uri?>? _widgetClicks;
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

    // A tap on a widget's chart opens the app with that widget's cell:
    // cold start (launch uri) and already running app (click stream).
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_openCellFromWidget);
    _widgetClicks = HomeWidget.widgetClicked.listen(_openCellFromWidget);

    // Option "capture cycle end": load its state and let the native side
    // re-plan its alarm (e.g. after an app update) to be safe.
    WidgetSyncService.loadCaptureCycleEnd().then((enabled) {
      if (!mounted) return;
      setState(() => _captureCycleEnd = enabled);
      if (enabled) WidgetSyncService.scheduleFinalFetch();
    });

    WidgetSyncService.loadChartClick().then((enabled) {
      if (!mounted) return;
      setState(() => _chartClick = enabled);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        WidgetSyncService.saveLocalizedLabels(context.l10n);
      }
    });

    // The home screen always shows the current cycle; older cycles are chosen
    // via history and apply only until returning to the app or until the cycle changes.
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
      // This widget's cell may be new: fetch missing data immediately.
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
    _widgetClicks?.cancel();
    _cycleTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _ensureCurrentCycle() {
    if (!mounted) return;
    final current = Cycle.containing(DateTime.now());
    ref.read(selectedCycleIdProvider.notifier).select(current.id);

    // Switch again on the next cycle change.
    _cycleTimer?.cancel();
    _cycleTimer = Timer(
      current.endsAt.difference(DateTime.now()) + const Duration(seconds: 1),
      _ensureCurrentCycle,
    );
  }

  /// Handles `cellscore://opencell?cell=<name>` from a widget tap: makes that
  /// cell the app's selected cell and shows its current cycle.
  Future<void> _openCellFromWidget(Uri? uri) async {
    if (uri == null || uri.host != 'opencell' || !mounted) return;
    final name = uri.queryParameters['cell']?.trim().toUpperCase();
    if (name == null || !CellCoordinateCalculator.isValidName(name)) return;

    final repository = await ref.read(scoreRepositoryProvider.future);
    if (!mounted) return;

    final current = await repository.selectedCell();
    if (current?.id != name) {
      final coords = CellCoordinateCalculator.locationFromName(name);
      final cell = Cell(
        id: name,
        name: name,
        latitude: coords.lat,
        longitude: coords.lng,
      );
      await repository.saveCell(cell);
      await repository.selectCell(cell.id);
    }
    if (!mounted) return;

    // Back to the dashboard (e.g. if the history page was open) and show the
    // current cycle of that cell.
    Navigator.of(context).popUntil((route) => route.isFirst);
    ref.read(selectedCycleIdProvider.notifier).select(null);
    ref.invalidate(dashboardProvider);
    _ensureCurrentCycle();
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

  /// Testing phase: saves the log (login and request times) as a text file.
  Future<void> _exportLog() async {
    try {
      final bytes = await AppLog.readAll();
      if (!mounted) return;
      if (bytes.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.noLogAvailable)));
        return;
      }
      final date = DateTime.now().toIso8601String().substring(0, 10);
      final saved = await FilePicker.saveFile(
        dialogTitle: context.l10n.saveLog,
        fileName: 'cellscore_log_$date.txt',
        bytes: Uint8List.fromList(bytes),
      );
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.logSaved)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.logSaveError(e.toString()))),
        );
      }
    }
  }

  Future<void> _showSettingsDialog() async {
    var opacityValue = (await WidgetSyncService.loadOpacity()).toDouble();
    var captureEnd = _captureCycleEnd;
    var chartClick = _chartClick;
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text(context.l10n.settings),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.widgetTransparency,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(context.l10n.backgroundOpacity(opacityValue)),
                Slider(
                  value: opacityValue,
                  min: WidgetSyncService.minOpacity.toDouble(),
                  max: 100,
                  divisions: (100 - WidgetSyncService.minOpacity) ~/ 5,
                  label: '${opacityValue.round()} %',
                  onChanged: (v) => setStateDialog(() => opacityValue = v),
                  onChangeEnd: (v) async {
                    await WidgetSyncService.saveOpacity(v.round());
                  },
                ),
                Text(
                  context.l10n.widgetOpacityExplanation,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                SwitchListTile(
                  title: Text(context.l10n.captureCycleEnd),
                  subtitle: Text(
                    captureEnd
                        ? context.l10n.captureCycleEndEnabled
                        : context.l10n.captureCycleEndDisabled,
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: captureEnd,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) async {
                    setStateDialog(() => captureEnd = v);
                    setState(() => _captureCycleEnd = v);
                    await WidgetSyncService.saveCaptureCycleEnd(v);
                  },
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: Text(context.l10n.widgetChartClick),
                  subtitle: Text(
                    context.l10n.widgetChartClickSubtitle,
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: chartClick,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) async {
                    setStateDialog(() => chartClick = v);
                    setState(() => _chartClick = v);
                    await WidgetSyncService.saveChartClick(v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.l10n.close),
            ),
          ],
        ),
      ),
    );
  }

  static const _projectUrl = 'https://github.com/McBen/ingress_cell_score';

  Future<void> _openProjectLink() async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(_projectUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Fall through to the clipboard fallback.
    }
    if (opened || !mounted) return;
    // No browser available: copy the link instead.
    await Clipboard.setData(const ClipboardData(text: _projectUrl));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.linkCopied)));
  }

  void _showAbout() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.appTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.aboutContent),
            const SizedBox(height: 12),
            FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snapshot) {
                final version = snapshot.data?.version;
                final buildNumber = snapshot.data?.buildNumber;
                if (version == null) return const SizedBox.shrink();
                final versionStr = buildNumber != null && buildNumber.isNotEmpty
                    ? '$version+$buildNumber'
                    : version;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    context.l10n.versionLabel(versionStr),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
            InkWell(
              onTap: _openProjectLink,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  _projectUrl,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.close),
          ),
        ],
      ),
    );
  }

  /// The scheduler is the sole source for automatic fetches.
  void _onScoresUpdated() {
    if (!mounted) return;
    ref.invalidate(dashboardProvider);
  }

  void _onSessionExpired() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.loginExpired),
        action: SnackBarAction(
          label: context.l10n.intelLogin,
          onPressed: _loginToIntel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(dashboardProvider);
    final hasSessionAsync = ref.watch(hasIntelSessionProvider);
    final hasSession = hasSessionAsync.asData?.value ?? false;

    // New cell selected (including the first one): immediately check if data is missing.
    // The scheduler only fetches cells older than the current checkpoint.
    ref.listen(dashboardProvider, (previous, next) {
      if (previous == null || !previous.hasValue) return; // initial load
      final oldId = previous.value?.cell.id;
      final newId = next.value?.cell.id;
      if (newId != null && newId != oldId) {
        _scheduler?.checkNow();
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.appTitle),
        actions: [
          PopupMenuButton<_MenuAction>(
            tooltip: context.l10n.menu,
            onSelected: (action) {
              switch (action) {
                case _MenuAction.intelLogin:
                  _loginToIntel();
                case _MenuAction.settings:
                  _showSettingsDialog();
                case _MenuAction.exportLog:
                  _exportLog();
                case _MenuAction.about:
                  _showAbout();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _MenuAction.intelLogin,
                child: Text(context.l10n.intelLogin),
              ),
              PopupMenuItem(
                value: _MenuAction.settings,
                child: Text(context.l10n.settings),
              ),
              PopupMenuItem(
                value: _MenuAction.exportLog,
                child: Text(context.l10n.exportLog),
              ),
              PopupMenuItem(
                value: _MenuAction.about,
                child: Text(context.l10n.about),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: dashboard.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => _Message(
            text: context.l10n.localDataLoadError,
            onRetry: () {
              ref.invalidate(scoreRepositoryProvider);
              ref.invalidate(dashboardProvider);
            },
          ),
          data: (data) => data == null
              ? _Message(text: context.l10n.noCellSelected)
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
          Text(context.l10n.noScoresYet)
        else ...[
          ScoreSummary(
            score: score,
            // Score cards: table of all checkpoints.
            onScoresTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => CheckpointTablePage(score: score),
              ),
            ),
            // Status line ("X leads by ..."): statistics.
            onLeadTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => LeadStatsPage(score: score)),
            ),
          ),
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

enum _MenuAction { intelLogin, settings, exportLog, about }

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
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.loginSuccessful)));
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
                    context.l10n.noIntelCredentials,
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
              context.l10n.loginRequiredDescription,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onLogin,
              icon: const Icon(Icons.login),
              label: Text(context.l10n.loginAction),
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
                    ? context.l10n.currentCycle(cycle.yearCycleName)
                    : context.l10n.pastCycle(cycle.yearCycleName),
                style: TextStyle(
                  color: isCurrent
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : AppColors.warningOf(context),
                  fontSize: 12,
                ),
              ),
              // Tap opens the checkpoint time finder.
              InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CheckpointTimesPage(
                      initialDate: isCurrent ? DateTime.now() : cycle.startsAt,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        '${formatDayTime(cycle.startsAt)} – '
                        '${formatDayTime(cycle.endsAt)}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.event, size: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Only visible when a past cycle is displayed.
        if (!isCurrent) ...[
          FilledButton.tonalIcon(
            onPressed: () => ref
                .read(selectedCycleIdProvider.notifier)
                .select(currentCycle.id),
            icon: const Icon(Icons.update),
            label: Text(context.l10n.current),
          ),
          const SizedBox(width: 8),
        ],
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const CellHistoryPage())),
          icon: const Icon(Icons.history),
          label: Text(context.l10n.history),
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
    // Recalculate immediately upon returning to the app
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
          context.l10n.checkpointsInfo(
            widget.score.checkpoints.length,
            Cycle.checkpointCount,
          ),
          style: style,
        ),
        if (next != null)
          Text(
            context.l10n.nextCheckpointInfo(next.$1, formatTimeUntil(next.$2)),
            style: style,
          )
        else
          Text(context.l10n.cycleEnded, style: style),
        Text(
          context.l10n.dataTimestamp(formatDayTime(widget.score.updatedAt)),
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
              context.l10n.demoBannerText,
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
              FilledButton(onPressed: onRetry, child: Text(context.l10n.retry)),
            ],
          ],
        ),
      ),
    );
  }
}
