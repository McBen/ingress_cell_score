import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../auth/data/intel_session_storage.dart';
import '../../cells/domain/cell.dart';
import '../../widget_sync/domain/widget_sync_service.dart';
import '../data/demo_score_data.dart';
import '../data/intel_score_service_impl.dart';
import '../data/coalescing_intel_score_service.dart';
import '../data/logging_intel_score_service.dart';
import '../data/sqlite_score_repository.dart';
import '../domain/cell_score.dart';
import '../domain/cycle.dart';
import '../domain/intel_score_service.dart';
import '../domain/score_repository.dart';

final flutterSecureStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);

final intelSessionStorageProvider = Provider<IntelSessionStorage>(
  (ref) => IntelSessionStorage(ref.watch(flutterSecureStorageProvider)),
);

final hasIntelSessionProvider = FutureProvider<bool>((ref) async {
  final storage = ref.watch(intelSessionStorageProvider);
  final session = await storage.load();
  return session != null;
});

final intelScoreServiceProvider = Provider<IntelScoreService>(
  (ref) => CoalescingIntelScoreService(
    LoggingIntelScoreService(
      IntelScoreServiceImpl(ref.watch(intelSessionStorageProvider)),
    ),
  ),
);

final scoreRepositoryProvider = FutureProvider<ScoreRepository>((ref) async {
  final path = p.join(await getDatabasesPath(), databaseFileName);
  final database = await openAppDatabase(databaseFactory, path);
  ref.onDispose(database.close);

  final repository = SqliteScoreRepository(database);
  await seedDemoDataIfEmpty(repository, DateTime.now());
  await WidgetSyncService.sync(repository);
  return repository;
});

/// `null` bedeutet: neuester gespeicherter Cycle.
class SelectedCycleId extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? cycleId) => state = cycleId;
}

final selectedCycleIdProvider = NotifierProvider<SelectedCycleId, int?>(
  SelectedCycleId.new,
);

class DashboardData {
  const DashboardData({
    required this.cell,
    required this.cycles,
    required this.score,
  });

  final Cell cell;
  final List<Cycle> cycles;
  final CellScore? score;
}

/// Liest ausschließlich lokal; funktioniert damit auch offline.
final dashboardProvider = FutureProvider<DashboardData?>((ref) async {
  final wantedId = ref.watch(selectedCycleIdProvider);
  final repository = await ref.watch(scoreRepositoryProvider.future);

  final cell = await repository.selectedCell();
  if (cell == null) {
    return null;
  }
  final cycles = await repository.cyclesFor(cell.id);
  if (cycles.isEmpty) {
    return DashboardData(cell: cell, cycles: cycles, score: null);
  }
  final cycle = cycles.firstWhere(
    (c) => c.id == wantedId,
    orElse: () => cycles.first,
  );
  return DashboardData(
    cell: cell,
    cycles: cycles,
    score: await repository.loadScore(cell.id, cycle),
  );
});
