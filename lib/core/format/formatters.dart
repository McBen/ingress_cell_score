/// Kleine Formatierer, damit für M1 kein `intl` nötig ist.
library;

/// 1234567 -> "1.234.567"
String formatScore(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Kurzform für Achsenbeschriftungen: 950, 12k, 1,5k, 2,5M.
String formatCompact(num value) {
  String short(num v) {
    final text = v.toStringAsFixed(1);
    return (text.endsWith('.0') ? text.substring(0, text.length - 2) : text)
        .replaceAll('.', ',');
  }

  if (value.abs() >= 1000000) {
    return '${short(value / 1000000)}M';
  }
  if (value.abs() >= 1000) {
    return '${short(value / 1000)}k';
  }
  return value.round().toString();
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Lokale Zeit, "27.11. 09:00".
String formatDayTime(DateTime time) {
  final t = time.toLocal();
  return '${_two(t.day)}.${_two(t.month)}. ${_two(t.hour)}:${_two(t.minute)}';
}
