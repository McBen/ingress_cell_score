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
    // No automatic retries: errors are displayed, and the user triggers
    // the new attempt. Important as soon as Intel requests are added.
    ProviderScope(
      retry: (retryCount, error) => null,
      child: const IngressCellScoreApp(),
    ),
  );
}
