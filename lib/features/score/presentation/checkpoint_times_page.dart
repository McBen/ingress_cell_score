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

  late DateTime _day = _dateOnly(widget.initialDate);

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
    if (picked != null) setState(() => _day = _dateOnly(picked));
  }

  void _moveDay(int days) =>
      setState(() => _day = DateTime(_day.year, _day.month, _day.day + days));

  /// Checkpoint number counted since the epoch (`time = number * 5 h`).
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
    final nextDay = DateTime(_day.year, _day.month, _day.day + 1);
    final first = _firstGlobalIndexOnOrAfter(_day);
    final last = _firstGlobalIndexOnOrAfter(nextDay) - 1;
    final nowIndex = _firstGlobalIndexOnOrAfter(DateTime.now());
    final scheme = Theme.of(context).colorScheme;

    // One before and one after the day, shown muted.
    final indexes = [for (var g = first - 1; g <= last + 1; g++) g];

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
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: indexes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final g = indexes[i];
                final inDay = g >= first && g <= last;
                final time = DateTime.fromMillisecondsSinceEpoch(g * _interval);
                // Checkpoint 1..35 of the cycle it belongs to. Number 35 is
                // also the start of the next cycle.
                final cycle = Cycle((g - 1) ~/ Cycle.checkpointCount);
                final number = (g - 1) % Cycle.checkpointCount + 1;
                final isNext = g == nowIndex;
                final isPast = g < nowIndex;
                final muted = scheme.onSurfaceVariant;
                final color = inDay ? null : muted;

                return Card(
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
