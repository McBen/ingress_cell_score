import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cellscore/app/app.dart';
import 'package:cellscore/features/score/data/demo_score_data.dart';
import 'package:cellscore/features/score/presentation/providers.dart';
import 'package:material_ui/material_ui.dart' show Size;

import 'helpers/in_memory_score_repository.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final repository = InMemoryScoreRepository();
    await seedDemoDataIfEmpty(repository, DateTime.utc(2026, 11, 27, 8));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [scoreRepositoryProvider.overrideWith((ref) => repository)],
        child: const IngressCellScoreApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<FlSpot> spots(WidgetTester tester, int line) => tester
      .widget<LineChart>(find.byType(LineChart))
      .data
      .lineBarsData[line]
      .spots;

  testWidgets('Dashboard kennzeichnet Demo-Daten und zeigt 35 Checkpoints', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.textContaining('synthetische Testdaten'), findsOneWidget);
    expect(find.text('DEMO-CELL'), findsOneWidget);

    // Die Liste baut ihre Einträge lazy. Mit Banner, Cycle-Kopfzeile und der
    // breiten Test-Schrift liegt der Graph unterhalb des sichtbaren Bereichs.
    await tester.scrollUntilVisible(find.byType(LineChart), 200);
    expect(find.byType(LineChart), findsOneWidget);
    for (var line = 0; line < 2; line++) {
      expect(spots(tester, line), hasLength(35));
      expect(spots(tester, line).where((s) => s == FlSpot.nullSpot), isEmpty);
    }

    await tester.scrollUntilVisible(find.text('Checkpoints: 35 von 35'), 200);
    expect(find.text('Checkpoints: 35 von 35'), findsOneWidget);
  });
}
