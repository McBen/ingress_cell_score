import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Simple file log for the testing phase. Also runs in release builds.
///
/// One line per event: `Time | Source | Event | Text`. The file resides in the
/// app directory, rotates at approximately 512 KB (`cellscore.log.1` is the
/// previous file), and can be exported via the menu.
///
/// Never log session data, tokens, or cookies—only times, cell,
/// result, and error types.
class AppLog {
  AppLog._();

  static const fileName = 'cellscore.log';
  static const _maxBytes = 512 * 1024;

  /// `app` or `background` (widget background isolate).
  static String source = 'app';

  /// Write operations run sequentially so lines do not get interleaved.
  static Future<void> _queue = Future<void>.value();

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}$fileName');
  }

  /// Appends a line. Write errors are swallowed: the log must never disrupt the app.
  static void write(String event, String message) {
    final line = '${_timestamp(DateTime.now())} | $source | $event | $message';
    developer.log(line, name: 'AppLog');
    _queue = _queue.then((_) => _append('$line\n')).catchError((Object _) {});
  }

  /// Waits until all previous lines have been written. Important before a
  /// background isolate terminates.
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

  /// Previous and current file, for exporting. Empty if no log exists yet.
  static Future<Uint8List> readAll() async {
    await flush();
    final file = await _file();
    final previous = File('${file.path}.1');
    final out = BytesBuilder();
    if (await previous.exists()) out.add(await previous.readAsBytes());
    if (await file.exists()) out.add(await file.readAsBytes());
    return out.takeBytes();
  }

  /// `2026-12-15 10:38:12 +01:00` (local time with offset from UTC).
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

  /// For tests: text instead of bytes.
  static Future<String> readAllAsString() async =>
      utf8.decode(await readAll(), allowMalformed: true);
}
