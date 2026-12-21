/// Kleine Formatierer. Tausendertrenner und Dezimalzeichen richten sich nach
/// der Sprache (de: 1.234.567 / 1,5k, en: 1,234,567 / 1.5k).
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:intl/intl.dart';

/// Aktuelle Sprache: die von der App gesetzte (Intl.defaultLocale), sonst die
/// des Systems. Unbekannte Sprachen fallen auf Englisch zurück.
String _locale() =>
    Intl.defaultLocale ?? PlatformDispatcher.instance.locale.toLanguageTag();

NumberFormat _numberFormat({int maxFractionDigits = 0}) {
  NumberFormat build(String locale) => NumberFormat.decimalPattern(locale)
    ..maximumFractionDigits = maxFractionDigits
    ..minimumFractionDigits = 0;
  try {
    return build(Intl.canonicalizedLocale(_locale()));
  } catch (_) {
    return build('en_US');
  }
}

/// 1234567 -> "1.234.567" (de) / "1,234,567" (en)
String formatScore(int value) => _numberFormat().format(value);

/// Kurzform für Achsenbeschriftungen: 950, 12k, 1,5k, 2,5M (de) / 1.5k (en).
String formatCompact(num value) {
  final nf = _numberFormat(maxFractionDigits: 1);
  if (value.abs() >= 1000000) {
    return '${nf.format(value / 1000000)}M';
  }
  if (value.abs() >= 1000) {
    return '${nf.format(value / 1000)}k';
  }
  return value.round().toString();
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Lokale Zeit, "27.11. 09:00".
String formatDayTime(DateTime time) {
  final t = time.toLocal();
  return '${_two(t.day)}.${_two(t.month)}. ${_two(t.hour)}:${_two(t.minute)}';
}

/// Verbleibende Zeit bis zum Checkpoint minutenaugenau formatiert.
String formatTimeUntil(Duration duration) {
  if (duration.isNegative) return '0 Min.';
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (hours > 0) {
    return '$hours Std. $minutes Min.';
  } else {
    return '$minutes Min.';
  }
}
