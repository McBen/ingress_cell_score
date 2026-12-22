import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../../../core/localization/localization_extension.dart';
import '../domain/cycle.dart';

/// Pick a date and see all checkpoint times around it (the checkpoints of that
/// day plus the one before and the one after). Checkpoints are every 5 hours
/// since the Unix epoch, so their local times shift from day to day.
class CheckpointTimesPage extends StatefulWidget {
  const CheckpointTimesPage({required this.initialDate, super.key});

  final DateTime initialDate;

  @override
  State<CheckpointTimesPage> createState() => _CheckpointTimesPageState();
}

class _CheckpointTimesPageState extends State<CheckpointTimesPage> {
  static const _interval = Duration.millisecondsPerHour * 5;
  static const _itemCount = 200000;
  static const _halfCount = 100000;
  static const double _estimatedItemHeight = 88.0;

  late DateTime _day = _dateOnly(widget.initialDate);
  late final ScrollController _scrollController;
  bool _isJumping = false;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController(
      initialScrollOffset: _halfCount * _estimatedItemHeight,
    );
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_isJumping || !_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final index = (offset / _estimatedItemHeight).floor();
    final baseG = _firstGlobalIndexOnOrAfter(_day);
    final currentG = baseG + index - _halfCount;
    final time = DateTime.fromMillisecondsSinceEpoch(currentG * _interval);
    final newDay = _dateOnly(time);
    if (newDay != _day) {
      setState(() {
        _day = newDay;
      });
    }
  }

  static DateTime _dateOnly(DateTime t) {
    final local = t.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2012),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _day = _dateOnly(picked));
      _jumpToDay();
    }
  }

  void _moveDay(int days) {
    setState(() => _day = DateTime(_day.year, _day.month, _day.day + days));
    _jumpToDay();
  }

  void _jumpToDay() {
    if (!_scrollController.hasClients) return;
    _isJumping = true;
    _scrollController.jumpTo(_halfCount * _estimatedItemHeight);
    // Allow scroll listener after jump settles
    Future.microtask(() {
      if (mounted) _isJumping = false;
    });
  }

  int _firstGlobalIndexOnOrAfter(DateTime t) =>
      (t.millisecondsSinceEpoch / _interval).ceil();

  String _weekday(BuildContext context, DateTime t) {
    try {
      return DateFormat.E(Localizations.localeOf(context).toLanguageTag())
          .format(t);
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final nowIndex = _firstGlobalIndexOnOrAfter(DateTime.now());
    final scheme = Theme.of(context).colorScheme;
    final baseG = _firstGlobalIndexOnOrAfter(_day);

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.checkpointTimesTitle)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: context.l10n.previousDay,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _moveDay(-1),
                ),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_month),
                    label: Text(
                      '${_weekday(context, _day)} '
                      '${MaterialLocalizations.of(context).formatMediumDate(_day)}',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.nextDay,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _moveDay(1),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _itemCount,
              itemBuilder: (context, i) {
                final g = baseG + i - _halfCount;
                final time = DateTime.fromMillisecondsSinceEpoch(g * _interval);
                final itemDay = _dateOnly(time);
                final inDay = itemDay == _day;
                final cycle = Cycle((g - 1) ~/ Cycle.checkpointCount);
                final number = (g - 1) % Cycle.checkpointCount + 1;
                final isNext = g == nowIndex;
                final isPast = g < nowIndex;
                final muted = scheme.onSurfaceVariant;
                final color = inDay ? null : muted;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: Text(
                        'CP $number',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                      title: Text(
                        '${_weekday(context, time)} ${formatDayTime(time)}',
                        style: TextStyle(
                          color: isPast ? muted : color,
                          fontWeight: isNext ? FontWeight.bold : null,
                        ),
                      ),
                      subtitle: Text(
                        context.l10n.cycleWithName(cycle.yearCycleName),
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      trailing: isNext
                          ? Chip(label: Text(context.l10n.nextBadge))
                          : null,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
