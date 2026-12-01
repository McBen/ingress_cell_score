import 'package:flutter_test/flutter_test.dart';
import 'package:ingress_cell_score/features/score/data/intel_score_parser.dart';
import 'package:ingress_cell_score/features/score/domain/intel_score_service.dart';

const fixtureJson = '''
{
  "result": {
    "gameScore": ["1613026","2426368"],
    "regionName": "NR02-GOLF-12",
    "regionVertices": [[51073894,7992936],[52405415,8387032],[52517295,6630267],[51176688,6317155]],
    "topAgents": [{"team":"RESISTANCE","nick":"W4lk3r"},{"team":"ENLIGHTENED","nick":"HdB0097"},{"team":"ENLIGHTENED","nick":"zapres"}],
    "timeToEndOfBaseCycleMs": 12897892,
    "scoreHistory": [
      ["34","1466977","2986740"],
      ["33","1463285","2475125"],
      ["32","1476377","2399750"],
      ["31","1483221","2391565"],
      ["30","1479763","2387696"],
      ["29","1442776","2379503"],
      ["28","1421999","2392222"],
      ["27","1423026","2391157"],
      ["26","1621304","2403600"],
      ["25","1770941","2401123"],
      ["24","1772542","2406244"],
      ["23","1771202","2407411"],
      ["22","1770702","2405905"],
      ["21","1648910","2409126"],
      ["20","1638034","2397760"],
      ["19","1632977","2489363"],
      ["18","1633845","2491329"],
      ["17","1641431","2503460"],
      ["16","1463218","2427723"],
      ["15","1643199","2458904"],
      ["14","1655737","2465115"],
      ["13","1655907","2465136"],
      ["12","1658107","2460698"],
      ["11","1632132","2607776"],
      ["10","1640863","2593940"],
      ["9","1658919","2313920"],
      ["8","1658670","2313473"],
      ["7","1664623","2312490"],
      ["6","1666305","2319898"],
      ["5","1664526","2310723"],
      ["4","1659749","2318447"],
      ["3","1658874","2311797"],
      ["2","1654832","2349467"],
      ["1","1647916","2347952"]
    ]
  }
}
''';

void main() {
  group('IntelScoreParser', () {
    test('parst Echte Intel-Fixture korrekt', () {
      const parser = IntelScoreParser();
      final fetchedAt = DateTime.utc(2026, 11, 27, 12, 0);
      final score = parser.parse(fixtureJson, fetchedAt: fetchedAt);

      expect(score.cell.name, 'NR02-GOLF-12');
      expect(score.cell.id, 'NR02-GOLF-12');
      expect(score.cell.isDemo, isFalse);

      expect(score.reported, isNotNull);
      expect(score.reported?.enlightened, 1613026);
      expect(score.reported?.resistance, 2426368);

      expect(score.checkpoints, hasLength(34));
      expect(score.checkpoints.first.checkpoint, 1);
      expect(score.checkpoints.first.enlightened, 1647916);
      expect(score.checkpoints.first.resistance, 2347952);

      expect(score.checkpoints.last.checkpoint, 34);
      expect(score.checkpoints.last.enlightened, 1466977);
      expect(score.checkpoints.last.resistance, 2986740);
    });

    test('wirft IntelInvalidResponseException bei ungültigem JSON', () {
      const parser = IntelScoreParser();
      expect(
        () => parser.parse('kein json', fetchedAt: DateTime.utc(2026)),
        throwsA(isA<IntelInvalidResponseException>()),
      );
    });

    test('wirft IntelNoScoreDataException bei leerer History', () {
      const parser = IntelScoreParser();
      const emptyJson =
          '{"result": {"regionName": "NR02-GOLF-12", "scoreHistory": []}}';
      expect(
        () => parser.parse(emptyJson, fetchedAt: DateTime.utc(2026)),
        throwsA(isA<IntelNoScoreDataException>()),
      );
    });
  });
}
