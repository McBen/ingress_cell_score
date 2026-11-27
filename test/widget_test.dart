import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ingress_cell_score/app/app.dart';
import 'package:ingress_cell_score/features/score/data/demo_score_data.dart';
import 'package:ingress_cell_score/features/score/presentation/providers.dart';
import 'package:material_ui/material_ui.dart' show ChoiceChip, Size;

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
    expect(find.byType(LineChart), findsOneWidget);
    for (var line = 0; line < 2; line++) {
      expect(spots(tester, line), hasLength(35));
      expect(spots(tester, line).where((s) => s == FlSpot.nullSpot), isEmpty);
    }

    await tester.scrollUntilVisible(find.text('Checkpoints: 35 von 35'), 200);
    expect(find.text('Checkpoints: 35 von 35'), findsOneWidget);
  });

  testWidgets('Älterer Cycle zeigt Lücken statt Nullwerten', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byType(ChoiceChip).last);
    await tester.pumpAndSettle();

    for (var line = 0; line < 2; line++) {
      final all = spots(tester, line);
      expect(all, hasLength(35));
      for (var cp = 1; cp <= 35; cp++) {
        expect(all[cp - 1] == FlSpot.nullSpot, demoGaps.contains(cp));
      }
      expect(all.where((s) => s != FlSpot.nullSpot && s.y == 0), isEmpty);
    }
  });
}
