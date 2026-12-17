import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import 'widget_snapshot.dart';

class WidgetChartGenerator {
  /// [key] keeps one chart file per target (`global` or a widget id). With a
  /// single shared file, every widget showed the chart that was written last.
  static Future<String?> generate(
    WidgetSnapshot snapshot, {
    String key = 'global',
  }) async {
    if (snapshot.history.isEmpty) return null;

    const width = 300.0;
    const height = 50.0;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, width, height));

    final isDark =
        ui.PlatformDispatcher.instance.platformBrightness == ui.Brightness.dark;
    // Transparent: the widget background (day/night resource) shows through.
    final gridColor = isDark
        ? const Color(0xFF2F4563)
        : const Color(0xFFD3DCE7);
    final enlColor = isDark ? const Color(0xFF26B66D) : const Color(0xFF16834C);
    final resColor = isDark ? const Color(0xFF48A9FF) : const Color(0xFF1676D2);

    int minY = double.maxFinite.toInt();
    int maxY = 0;
    for (final row in snapshot.history) {
      if (row.length >= 3) {
        minY = minY < row[1] ? minY : row[1];
        minY = minY < row[2] ? minY : row[2];
        maxY = maxY > row[1] ? maxY : row[1];
        maxY = maxY > row[2] ? maxY : row[2];
      }
    }

    if (maxY <= minY) maxY = minY + 1000;
    final range = (maxY - minY).toDouble();

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    canvas.drawLine(
      const Offset(0, height / 2),
      Offset(width, height / 2),
      gridPaint,
    );

    final enlPaint = Paint()
      ..color = enlColor
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final resPaint = Paint()
      ..color = resColor
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final enlPath = Path();
    final resPath = Path();

    bool enlStarted = false;
    bool resStarted = false;

    for (int i = 0; i < snapshot.history.length; i++) {
      final row = snapshot.history[i];
      final x = (i / (35 - 1)) * width;

      final enlY = height - ((row[1] - minY) / range) * (height - 10) - 5;
      if (!enlStarted) {
        enlPath.moveTo(x, enlY);
        enlStarted = true;
      } else {
        enlPath.lineTo(x, enlY);
      }

      final resY = height - ((row[2] - minY) / range) * (height - 10) - 5;
      if (!resStarted) {
        resPath.moveTo(x, resY);
        resStarted = true;
      } else {
        resPath.lineTo(x, resY);
      }
    }

    canvas.drawPath(enlPath, enlPaint);
    canvas.drawPath(resPath, resPaint);

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;

    final buffer = byteData.buffer.asUint8List();
    final tempDir = await getTemporaryDirectory();
    final safeKey = key.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final file = File('${tempDir.path}/widget_chart_$safeKey.png');
    await file.writeAsBytes(buffer);
    return file.path;
  }
}
