import 'package:material_ui/material_ui.dart';

import '../features/cells/presentation/widget_config_page.dart';
import '../features/score/presentation/dashboard_page.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';

class IngressCellScoreApp extends StatelessWidget {
  const IngressCellScoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cell Score',
      debugShowCheckedModeBanner: false,
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: ThemeMode.system,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: [
        Locale('de'), // German
        Locale('en'), // English
      ],
      onGenerateRoute: (settings) {
        if (settings.name != null &&
            settings.name!.startsWith('/widget_config')) {
          final uri = Uri.parse(settings.name!);
          final appWidgetId =
              int.tryParse(uri.queryParameters['appWidgetId'] ?? '') ?? 0;
          return MaterialPageRoute(
            builder: (_) => WidgetConfigPage(appWidgetId: appWidgetId),
          );
        }
        return MaterialPageRoute(builder: (_) => const DashboardPage());
      },
    );
  }
}
