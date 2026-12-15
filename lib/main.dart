import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/logging/app_log.dart';
import 'features/widget_sync/widget_background.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AppLog.write('app', 'gestartet');
  // Lets the Android widgets request a refresh while the app is not running.
  unawaited(HomeWidget.registerInteractivityCallback(widgetBackgroundCallback));

  runApp(
    // Kein automatisches Wiederholen: Fehler werden angezeigt, der Nutzer löst
    // den neuen Versuch aus. Wichtig, sobald Intel-Requests dazukommen.
    ProviderScope(
      retry: (retryCount, error) => null,
      child: const IngressCellScoreApp(),
    ),
  );
}
