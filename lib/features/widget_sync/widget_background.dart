import 'dart:developer' as developer;
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/logging/app_log.dart';
import '../score/domain/score_update_scheduler.dart';
import '../score/presentation/providers.dart';

/// Entry point for refreshes requested by the Android widgets while the app is
/// not running (see WidgetRefresh.kt). Runs in a background isolate; the native
/// side only asks when the screen is on and unlocked and the widgets' data is
/// older than the current checkpoint.
///
/// Registered in `main()` via `HomeWidget.registerInteractivityCallback`.
@pragma('vm:entry-point')
Future<void> widgetBackgroundCallback(Uri? uri) async {
  final kind = uri?.host ?? '';
  if (kind != 'refresh' && kind != 'finalfetch') return;

  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  AppLog.source = 'background';
  AppLog.write(
    kind,
    kind == 'finalfetch'
        ? 'Cycle-Abschluss-Abruf gestartet'
        : 'Hintergrund-Refresh gestartet',
  );

  final container = ProviderContainer(retry: (retryCount, error) => null);
  try {
    final scheduler = ScoreUpdateScheduler(
      repositoryProvider: () => container.read(scoreRepositoryProvider.future),
      serviceProvider: () => container.read(intelScoreServiceProvider),
      sessionStorageProvider: () =>
          container.read(intelSessionStorageProvider).load(),
    );
    if (kind == 'finalfetch') {
      await scheduler.refreshFinal();
    } else {
      await scheduler.refreshOnce();
    }
    AppLog.write(kind, 'Hintergrund-Abruf beendet');
  } catch (e) {
    AppLog.write(kind, 'Hintergrund-Abruf fehlgeschlagen: ${e.runtimeType}');
    // The native side retries with a back-off, as long as the checkpoint is
    // not marked as refreshed.
    developer.log(
      'Background refresh failed: $e',
      name: 'AutoSync',
      level: 900,
    );
  } finally {
    container.dispose();
    // The isolate is about to terminate: write all lines first.
    await AppLog.flush();
  }
}
