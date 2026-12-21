import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../auth/data/intel_session_storage.dart';
import '../../cells/domain/cell_coordinate_calculator.dart';
import '../../widget_sync/domain/widget_sync_service.dart';
import 'cycle.dart';
import 'intel_score_service.dart';
import 'score_repository.dart';

/// Fetches the score from Intel, but only when
///  1. the last refresh does not yet include the current checkpoint
///     (checkpoint index = unix time / 5 h), and
///  2. something is actually visible: the app is in the foreground (which
///     implies the screen is on and unlocked) or home-screen widgets are shown.
///
/// There is no polling. While visible, one timer waits for the next checkpoint
/// boundary. When visibility is lost, all timers are cancelled; when it
/// returns, a check runs immediately.
class ScoreUpdateScheduler with WidgetsBindingObserver {
  ScoreUpdateScheduler({
    required this.repositoryProvider,
    required this.serviceProvider,
    required this.sessionStorageProvider,
    this.onUpdated,
    this.onSessionExpired,
  });

  /// Called after new scores were stored (e.g. to refresh the dashboard).
  final void Function()? onUpdated;

  /// Called when Intel asks for a new login. No retry follows.
  final void Function()? onSessionExpired;

  final Future<ScoreRepository> Function() repositoryProvider;
  final IntelScoreService Function() serviceProvider;
  final Future<StoredIntelSession?> Function() sessionStorageProvider;

  static const checkpointLength = Duration(hours: 5);
  static const maxRetries = 5;
  static const baseRetryDelay = Duration(minutes: 2);

  /// Small delay after the boundary so the server has the new checkpoint.
  static const checkpointGrace = Duration(seconds: 15);

  /// Random extra delay (0 up to this value) after each checkpoint, so that
  /// not all users send their request at the same second.
  static const checkpointJitter = Duration(seconds: 180);
  static const retryJitter = Duration(seconds: 30);
  static final _random = Random();

  Timer? _checkpointTimer;
  Timer? _retryTimer;
  int _retryCount = 0;
  bool _started = false;
  bool _running = false;
  bool _appVisible = false;
  bool _widgetsVisible = false;

  Timer? _heartbeat;

  bool get _isVisible => _started && (_appVisible || _widgetsVisible);

  /// Index of the 5-hour checkpoint window containing [time].
  static int checkpointIndex(DateTime time) =>
      time.millisecondsSinceEpoch ~/ checkpointLength.inMilliseconds;

  void start() {
    if (_started) return;
    _started = true;
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    // lifecycleState is null before the first frame; the app was just opened.
    final state = binding.lifecycleState;
    _appVisible = state == null || state == AppLifecycleState.resumed;
    _updateHeartbeat();
    _onVisibilityChanged();
  }

  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _started = false;
    _appVisible = false;
    _updateHeartbeat();
    _cancelTimers();
  }

  /// Tells the native background refresh that the app handles fetching itself
  /// (prevents duplicate requests).
  void _updateHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
    if (_started && _appVisible) {
      WidgetSyncService.markAppVisible(true);
      _heartbeat = Timer.periodic(
        const Duration(seconds: 60),
        (_) => WidgetSyncService.markAppVisible(true),
      );
    } else {
      WidgetSyncService.markAppVisible(false);
    }
  }

  /// To be called by the widget side (e.g. via the native widget provider /
  /// method channel) when home-screen widgets become visible or hidden.
  /// The screen being locked must be reported as `false` there too.
  void setWidgetsVisible(bool visible) {
    if (_widgetsVisible == visible) return;
    _widgetsVisible = visible;
    _onVisibilityChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (_appVisible == visible) return;
    _appVisible = visible;
    _updateHeartbeat();
    _onVisibilityChanged();
  }

  void _onVisibilityChanged() {
    if (_isVisible) {
      _checkAndUpdate();
    } else {
      _cancelTimers();
      _retryCount = 0;
    }
  }

  void _cancelTimers() {
    _checkpointTimer?.cancel();
    _checkpointTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void _scheduleNextCheckpoint() {
    _checkpointTimer?.cancel();
    _checkpointTimer = null;
    if (!_isVisible) return;

    final now = DateTime.now();
    final nextBoundary = DateTime.fromMillisecondsSinceEpoch(
      (checkpointIndex(now) + 1) * checkpointLength.inMilliseconds,
    );
    final delay =
        nextBoundary.difference(now) +
        checkpointGrace +
        Duration(
          milliseconds: _random.nextInt(checkpointJitter.inMilliseconds),
        );
    _checkpointTimer = Timer(delay, _checkAndUpdate);
  }

  Future<void> _checkAndUpdate() async {
    if (!_isVisible || _running) return;
    _running = true;
    var failed = false;
    try {
      await _fetchDue(mayRequest: () => _isVisible);
      _retryCount = 0;
    } on IntelSessionExpiredException {
      // Retrying does not help; ask the user to log in again.
      onSessionExpired?.call();
    } catch (e) {
      failed = true;
      developer.log('AutoSync error: $e', name: 'AutoSync', level: 900);
    } finally {
      _running = false;
      if (failed) {
        _handleRetry();
      } else {
        _scheduleNextCheckpoint();
      }
    }
  }

  /// Runs the normal check right now (e.g. after a new Intel login). Same rules
  /// as the timers: only visible, only cells older than the current checkpoint.
  Future<void> checkNow() => _checkAndUpdate();

  /// One refresh pass without timers or visibility tracking, for the background
  /// isolate: the native side has already checked that the screen is on and
  /// unlocked. Throws on errors; the native side retries with a back-off.
  Future<void> refreshOnce() => _fetchDue(mayRequest: () => true);

  /// The extra request in the last 5 hours of a cycle (option "Cycle-Abschluss
  /// sichern"). Same rule as always: only cells older than the current
  /// checkpoint are fetched. Marks the cycle as done, also when Intel wants a
  /// new login (retrying would not help); other errors are rethrown so that the
  /// native side tries again.
  Future<void> refreshFinal() async {
    final cycleId = Cycle.containing(DateTime.now()).id;
    try {
      await _fetchDue(mayRequest: () => true);
    } on IntelSessionExpiredException {
      // fall through: done for this cycle
    } on IntelClientOutdatedException {
      // same
    }
    await WidgetSyncService.markFinalFetchDone(cycleId);
  }

  /// Fetches every cell whose last refresh is older than the current
  /// checkpoint, then syncs the widgets. Marks the checkpoint as handled
  /// ([WidgetSyncService.markRefreshed]) once nothing is left to do, so the
  /// native side stops asking.
  Future<void> _fetchDue({required bool Function() mayRequest}) async {
    final repository = await repositoryProvider();
    final now = DateTime.now();
    final currentIndex = checkpointIndex(now);

    // Without a session no request is made, but the widgets must still get
    // whatever is stored locally (e.g. the demo cell on the very first
    // start). Otherwise they stay empty until the first successful fetch.
    final storedSession = await sessionStorageProvider();
    if (storedSession == null) {
      await WidgetSyncService.sync(repository);
      await WidgetSyncService.markRefreshed(currentIndex);
      return;
    }

    final currentCycle = Cycle.containing(now);
    if (currentCycle.elapsedCheckpoints(now) == 0) {
      await WidgetSyncService.sync(repository);
      await WidgetSyncService.markRefreshed(currentIndex);
      return;
    }

    // Cells to keep fresh: the app's selected cell plus every cell that a
    // home-screen widget shows (each widget can have its own cell).
    final targets = <String, ({double lat, double lng})>{};
    final selected = await repository.selectedCell();
    if (selected != null && !selected.isDemo) {
      targets[selected.id] = (lat: selected.latitude, lng: selected.longitude);
    }
    for (final cellId in await WidgetSyncService.widgetCellIds()) {
      if (targets.containsKey(cellId) ||
          !CellCoordinateCalculator.isValidName(cellId)) {
        continue;
      }
      final location = CellCoordinateCalculator.locationFromName(cellId);
      targets[cellId] = (lat: location.lat, lng: location.lng);
    }
    if (targets.isEmpty) {
      // e.g. only a demo cell: nothing to fetch, but show it in the widgets
      await WidgetSyncService.sync(repository);
      await WidgetSyncService.markRefreshed(currentIndex);
      return;
    }

    var fetched = 0;
    try {
      for (final entry in targets.entries) {
        final score = await repository.loadScore(entry.key, currentCycle);
        final lastUpdate = score?.updatedAt;

        // Only fetch if the last refresh happened before the current checkpoint.
        if (lastUpdate != null && checkpointIndex(lastUpdate) >= currentIndex) {
          continue;
        }

        // Visibility may have changed while we were loading from storage.
        // (return: the checkpoint is NOT marked as handled)
        if (!mayRequest()) return;

        developer.log(
          'AutoSync: ${entry.key} is older than checkpoint $currentIndex. '
          'Fetching from Intel...',
          name: 'AutoSync',
        );
        try {
          final fetchedScore = await serviceProvider().fetchCellScore(
            latitude: entry.value.lat,
            longitude: entry.value.lng,
          );
          await repository.saveScore(fetchedScore);
          fetched++;
        } on IntelSessionExpiredException {
          // Needs a new login: retrying changes nothing until the next
          // checkpoint, so stop asking until then.
          await WidgetSyncService.markRefreshed(currentIndex);
          rethrow;
        } on IntelClientOutdatedException {
          await WidgetSyncService.markRefreshed(currentIndex);
          rethrow;
        }
      }
    } finally {
      // Local only: make widgets show what is stored, also after a partial
      // failure or when no request was needed.
      await WidgetSyncService.sync(repository);
    }

    await WidgetSyncService.markRefreshed(currentIndex);
    if (fetched > 0) {
      onUpdated?.call();
      developer.log(
        'AutoSync: Successfully updated $fetched cell(s).',
        name: 'AutoSync',
      );
    }
  }

  void _handleRetry() {
    if (!_isVisible) return;
    if (_retryCount < maxRetries) {
      _retryCount++;
      final delay =
          baseRetryDelay * _retryCount +
          Duration(milliseconds: _random.nextInt(retryJitter.inMilliseconds));
      developer.log(
        'AutoSync: Retrying in ${delay.inMinutes} minutes '
        '(attempt $_retryCount/$maxRetries)',
        name: 'AutoSync',
      );
      _retryTimer?.cancel();
      _retryTimer = Timer(delay, _checkAndUpdate);
    } else {
      developer.log(
        'AutoSync: Max retries reached. Waiting for next checkpoint or '
        'next time the app/widgets become visible.',
        name: 'AutoSync',
      );
      _retryCount = 0;
      _scheduleNextCheckpoint();
    }
  }
}
