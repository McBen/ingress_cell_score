import 'dart:ui' show FontFeature;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/localization_extension.dart';
import '../domain/cycle.dart';

/// Scrollable list with one card per cycle. Each card lists all 35
/// checkpoints compactly; the date is printed only on the first checkpoint of
/// a day. The next checkpoint is highlighted and cycles without Machina are
/// marked.
///
/// List index == cycle id - [_firstId]. Every card has the same fixed height
/// ([_itemExtent]), so layout stays cheap even for a very long list.
class CheckpointTimesPage extends StatefulWidget {
  const CheckpointTimesPage({required this.initialDate, super.key});

  final DateTime initialDate;

  @override
  State<CheckpointTimesPage> createState() => _CheckpointTimesPageState();
}

class _CheckpointTimesPageState extends State<CheckpointTimesPage> {
  static const double _headerHeight = 40;
  static const double _rowHeight = 24;
  static const double _cardPadding = 12;

  /// Header + 35 rows + padding top/bottom + 4 dp card margin top/bottom.
  static const double _itemExtent =
      _headerHeight + Cycle.checkpointCount * _rowHeight + 2 * _cardPadding + 8;

  static final _firstDate = DateTime(2012);
  static final _lastDate = DateTime(2100, 12, 31);
  static final int _firstId = Cycle.containing(_firstDate).id;
  static final int _itemCount = Cycle.containing(_lastDate).id - _firstId + 1;

  /// Cycle 2025.14 is the first cycle without Machina; every 13th cycle after
  /// it is Machina-free as well.
  static final int? _machinaFreeBaseId = _findCycleId('2025.14');

  static int? _findCycleId(String name) {
    var id = Cycle.containing(DateTime(2025, 1, 1)).id;
    for (var i = 0; i < 60; i++, id++) {
      if (Cycle(id).yearCycleName == name) return id;
    }
    return null;
  }

  static bool _isMachinaFree(Cycle cycle) {
    final base = _machinaFreeBaseId;
    if (base == null || cycle.id < base) return false;
    return (cycle.id - base) % 13 == 0;
  }

  late int _topId = Cycle.containing(widget.initialDate).id;
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController(
      initialScrollOffset: _offsetFor(_topId),
    )..addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  double _offsetFor(int id) => (id - _firstId) * _itemExtent;

  /// Keeps the title bar in sync with the cycle at the top of the list.
  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final index = (_scrollController.offset / _itemExtent).floor().clamp(
      0,
      _itemCount - 1,
    );
    final id = _firstId + index;
    if (id != _topId) setState(() => _topId = id);
  }

  void _goToCycle(int id) {
    final clamped = id.clamp(_firstId, _firstId + _itemCount - 1);
    setState(() => _topId = clamped);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(_offsetFor(clamped));
    }
  }

  Future<void> _pickDate() async {
    final top = Cycle(_topId).startsAt.toLocal();
    final picked = await showDatePicker(
      context: context,
      initialDate: top.isBefore(_firstDate)
          ? _firstDate
          : top.isAfter(_lastDate)
          ? _lastDate
          : top,
      firstDate: _firstDate,
      lastDate: _lastDate,
    );
    if (picked != null) _goToCycle(Cycle.containing(picked).id);
  }

  @override
  Widget build(BuildContext context) {
    final currentId = Cycle.containing(DateTime.now()).id;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.checkpointTimesTitle)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: context.l10n.previousCycle,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _goToCycle(_topId - 1),
                ),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_month),
                    label: Text(Cycle(_topId).yearCycleName),
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.nextCycle,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _goToCycle(_topId + 1),
                ),
                IconButton(
                  tooltip: context.l10n.current,
                  icon: const Icon(Icons.today),
                  onPressed: () => _goToCycle(currentId),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              itemExtent: _itemExtent,
              itemCount: _itemCount,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemBuilder: (context, i) => _CycleCard(
                cycle: Cycle(_firstId + i),
                isCurrent: _firstId + i == currentId,
                machinaFree: _isMachinaFree(Cycle(_firstId + i)),
                rowHeight: _rowHeight,
                headerHeight: _headerHeight,
                padding: _cardPadding,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CycleCard extends StatelessWidget {
  const _CycleCard({
    required this.cycle,
    required this.isCurrent,
    required this.machinaFree,
    required this.rowHeight,
    required this.headerHeight,
    required this.padding,
  });

  final Cycle cycle;
  final bool isCurrent;
  final bool machinaFree;
  final double rowHeight;
  final double headerHeight;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final now = DateTime.now();

    String fmt(DateFormat Function(String) make, DateTime t) {
      try {
        return make(locale).format(t);
      } catch (_) {
        return '';
      }
    }

    // Next checkpoint of the current cycle (null for other cycles).
    final nextCp = isCurrent ? cycle.nextCheckpoint(now)?.$1 : null;

    DateTime? previous;
    final rows = <Widget>[];
    for (var cp = 1; cp <= Cycle.checkpointCount; cp++) {
      final time = cycle.checkpointTime(cp).toLocal();
      final newDay =
          previous == null ||
          previous.year != time.year ||
          previous.month != time.month ||
          previous.day != time.day;
      previous = time;

      final isNext = cp == nextCp;
      final isPast = !time.isAfter(now);
      final color = isNext
          ? scheme.primary
          : isPast
          ? scheme.onSurfaceVariant
          : null;
      final style = TextStyle(
        color: color,
        fontWeight: isNext ? FontWeight.bold : null,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

      rows.add(
        Container(
          height: rowHeight,
          decoration: isNext
              ? BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                )
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Text('$cp', textAlign: TextAlign.end, style: style),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 96,
                child: Text(
                  newDay
                      ? '${fmt(DateFormat.E, time)} ${fmt(DateFormat.Md, time)}'
                      : '',
                  style: style,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                ),
              ),
              Text(fmt(DateFormat.Hm, time), style: style),
              if (isNext) ...[
                const Spacer(),
                Icon(Icons.arrow_left, size: 18, color: scheme.primary),
              ],
            ],
          ),
        ),
      );
    }

    return Card(
      shape: isCurrent
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: scheme.primary, width: 1.5),
            )
          : null,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: padding, horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: headerHeight,
              child: Row(
                children: [
                  const SizedBox(width: 6),
                  Text(
                    cycle.yearCycleName,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: isCurrent ? scheme.primary : null),
                  ),
                  const Spacer(),
                  if (machinaFree)
                    Chip(
                      avatar: const Icon(Icons.block, size: 16),
                      label: Text(context.l10n.machinaFree),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
            ...rows,
          ],
        ),
      ),
    );
  }
}
