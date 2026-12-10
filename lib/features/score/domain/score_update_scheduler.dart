import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';

import '../../auth/data/intel_session_storage.dart';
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
  });

  final Future<ScoreRepository> Function() repositoryProvider;
  final IntelScoreService Function() serviceProvider;
  final Future<StoredIntelSession?> Function() sessionStorageProvider;

  static const checkpointLength = Duration(hours: 5);
  static const maxRetries = 5;
  static const baseRetryDelay = Duration(minutes: 2);

  /// Small delay after the boundary so the server has the new checkpoint.
  static const checkpointGrace = Duration(seconds: 15);

  Timer? _checkpointTimer;
  Timer? _retryTimer;
  int _retryCount = 0;
  bool _started = false;
  bool _running = false;
  bool _appVisible = false;
  bool _widgetsVisible = false;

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
    _onVisibilityChanged();
  }

  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _started = false;
    _cancelTimers();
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
    final delay = nextBoundary.difference(now) + checkpointGrace;
    _checkpointTimer = Timer(delay, _checkAndUpdate);
  }

  Future<void> _checkAndUpdate() async {
    if (!_isVisible || _running) return;
    _running = true;
    var failed = false;
    try {
      final storedSession = await sessionStorageProvider();
      if (storedSession == null) return; // No session, do not attempt update

      final repository = await repositoryProvider();
      final cell = await repository.selectedCell();
      if (cell == null || cell.isDemo) return;

      final now = DateTime.now();
      final currentCycle = Cycle.containing(now);
      if (currentCycle.elapsedCheckpoints(now) == 0) return;

      final score = await repository.loadScore(cell.id, currentCycle);
      final lastUpdate = score?.updatedAt;
      final currentIndex = checkpointIndex(now);

      // Only fetch if the last refresh happened before the current checkpoint.
      final needsUpdate =
          lastUpdate == null || checkpointIndex(lastUpdate) < currentIndex;
      if (!needsUpdate) {
        // No request needed. Only local work: make sure the widgets show what
        // is stored (e.g. after the app was in the background).
        await WidgetSyncService.sync(repository);
        return;
      }

      // Visibility may have changed while we were loading from storage.
      if (!_isVisible) return;

      developer.log(
        'AutoSync: Last refresh is older than checkpoint $currentIndex. '
        'Fetching from Intel...',
        name: 'AutoSync',
      );

      final service = serviceProvider();
      final fetchedScore = await service.fetchCellScore(
        latitude: cell.latitude,
        longitude: cell.longitude,
      );
      await repository.saveScore(fetchedScore);
      await WidgetSyncService.sync(repository);

      developer.log('AutoSync: Successfully updated scores.', name: 'AutoSync');
      _retryCount = 0;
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

  void _handleRetry() {
    if (!_isVisible) return;
    if (_retryCount < maxRetries) {
      _retryCount++;
      final delay = baseRetryDelay * _retryCount;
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
