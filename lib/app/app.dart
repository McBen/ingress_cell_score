import 'package:material_ui/material_ui.dart';

import '../features/score/presentation/dashboard_page.dart';
import 'theme.dart';

class IngressCellScoreApp extends StatelessWidget {
  const IngressCellScoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ingress Cell Score',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const DashboardPage(),
    );
  }
}
