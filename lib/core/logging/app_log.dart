import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Einfaches Datei-Log für die Testphase. Läuft auch im Release-Build.
///
/// Eine Zeile pro Ereignis: `Zeit | Quelle | Ereignis | Text`. Die Datei liegt im
/// App-Verzeichnis, wird bei etwa 512 KB rotiert (`cellscore.log.1` ist die
/// vorherige Datei) und lässt sich über das Menü exportieren.
///
/// Nie Sitzungsdaten, Tokens oder Cookies loggen, nur Zeiten, Zelle,
/// Ergebnis und Fehlertypen.
class AppLog {
  AppLog._();

  static const fileName = 'cellscore.log';
  static const _maxBytes = 512 * 1024;

  /// `app` oder `background` (Hintergrund-Isolate des Widgets).
  static String source = 'app';

  /// Schreibzugriffe laufen nacheinander, damit Zeilen nicht durcheinander geraten.
  static Future<void> _queue = Future<void>.value();

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}$fileName');
  }

  /// Hängt eine Zeile an. Fehler beim Schreiben werden verschluckt: Das Log
  /// darf die App nie stören.
  static void write(String event, String message) {
    final line = '${_timestamp(DateTime.now())} | $source | $event | $message';
    developer.log(line, name: 'AppLog');
    _queue = _queue.then((_) => _append('$line\n')).catchError((Object _) {});
  }

  /// Wartet, bis alle bisherigen Zeilen geschrieben sind. Wichtig, bevor ein
  /// Hintergrund-Isolate endet.
  static Future<void> flush() => _queue;

  static Future<void> _append(String line) async {
    final file = await _file();
    if (await file.exists() && await file.length() > _maxBytes) {
      final previous = File('${file.path}.1');
      if (await previous.exists()) await previous.delete();
      await file.rename(previous.path);
    }
    await file.writeAsString(line, mode: FileMode.append, flush: true);
  }

  /// Vorherige und aktuelle Datei, zum Exportieren. Leer, wenn es noch kein Log gibt.
  static Future<Uint8List> readAll() async {
    await flush();
    final file = await _file();
    final previous = File('${file.path}.1');
    final out = BytesBuilder();
    if (await previous.exists()) out.add(await previous.readAsBytes());
    if (await file.exists()) out.add(await file.readAsBytes());
    return out.takeBytes();
  }

  /// `2026-12-15 10:38:12 +01:00` (lokale Zeit mit Abweichung zu UTC).
  static String _timestamp(DateTime time) {
    final t = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    final offset = t.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = two(offset.inHours.abs());
    final minutes = two(offset.inMinutes.abs() % 60);
    return '${t.year}-${two(t.month)}-${two(t.day)} '
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)} $sign$hours:$minutes';
  }

  /// Für Tests: Text statt Bytes.
  static Future<String> readAllAsString() async =>
      utf8.decode(await readAll(), allowMalformed: true);
}
