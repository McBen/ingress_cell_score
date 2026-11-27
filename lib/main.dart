import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';

void main() {
  runApp(
    // Kein automatisches Wiederholen: Fehler werden angezeigt, der Nutzer löst
    // den neuen Versuch aus. Wichtig, sobald Intel-Requests dazukommen.
    ProviderScope(
      retry: (retryCount, error) => null,
      child: const IngressCellScoreApp(),
    ),
  );
}
