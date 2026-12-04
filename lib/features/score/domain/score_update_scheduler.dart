import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';

import '../../auth/data/intel_session_storage.dart';
import '../../widget_sync/domain/widget_sync_service.dart';
import 'cycle.dart';
import 'intel_score_service.dart';
import 'score_repository.dart';

class ScoreUpdateScheduler with WidgetsBindingObserver {
  ScoreUpdateScheduler({
    required this.repositoryProvider,
    required this.serviceProvider,
    required this.sessionStorageProvider,
  });

  final Future<ScoreRepository> Function() repositoryProvider;
  final IntelScoreService Function() serviceProvider;
  final Future<StoredIntelSession?> Function() sessionStorageProvider;

  Timer? _timer;
  int _retryCount = 0;
  static const maxRetries = 5;
  static const baseRetryDelay = Duration(minutes: 2);

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _checkAndUpdate();
    _timer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => _checkAndUpdate(),
    );
  }

  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _timer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAndUpdate();
    }
  }

  Future<void> _checkAndUpdate() async {
    try {
      final storedSession = await sessionStorageProvider();
      if (storedSession == null) {
        return; // No session, do not attempt update
      }

      final repository = await repositoryProvider();
      final cell = await repository.selectedCell();
      if (cell == null || cell.isDemo) return;

      final now = DateTime.now();
      final currentCycle = Cycle.containing(now);
      final expectedElapsed = currentCycle.elapsedCheckpoints(now);

      if (expectedElapsed == 0) return;

      final score = await repository.loadScore(cell.id, currentCycle);
      final recordedCount = score?.checkpoints.length ?? 0;

      final lastUpdate = score?.updatedAt;
      final needsUpdate =
          recordedCount < expectedElapsed ||
          (lastUpdate != null &&
              now.difference(lastUpdate) > const Duration(hours: 5));

      if (needsUpdate) {
        developer.log(
          'AutoSync: New checkpoint expected ($recordedCount / $expectedElapsed). Fetching from Intel...',
          name: 'AutoSync',
        );

        final service = serviceProvider();
        final fetchedScore = await service.fetchCellScore(
          latitude: cell.latitude,
          longitude: cell.longitude,
        );
        await repository.saveScore(fetchedScore);
        await WidgetSyncService.sync(repository);

        developer.log(
          'AutoSync: Successfully updated scores.',
          name: 'AutoSync',
        );
        _retryCount = 0;
      }
    } catch (e) {
      developer.log('AutoSync error: $e', name: 'AutoSync', level: 900);
      _handleRetry();
    }
  }

  void _handleRetry() {
    if (_retryCount < maxRetries) {
      _retryCount++;
      final delay = baseRetryDelay * _retryCount;
      developer.log(
        'AutoSync: Retrying in ${delay.inMinutes} minutes (attempt $_retryCount/$maxRetries)',
        name: 'AutoSync',
      );
      Timer(delay, _checkAndUpdate);
    } else {
      developer.log(
        'AutoSync: Max retries reached. Waiting for next interval.',
        name: 'AutoSync',
      );
      _retryCount = 0;
    }
  }
}
