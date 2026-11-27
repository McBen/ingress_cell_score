import 'dart:math' as math;

/// "Runde" Achsenteilung: Schrittweite 1, 2 oder 5 mal Zehnerpotenz.
class ChartScale {
  const ChartScale({required this.maximum, required this.interval});

  factory ChartScale.forMaximum(int highest) {
    // Etwas Luft nach oben; bei lauter Nullen bleibt eine gültige Achse.
    final target = math.max(highest * 1.08, 10);
    final rough = target / 4;
    final magnitude =
        math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
    final step = [1, 2, 5, 10]
        .map((factor) => factor * magnitude)
        .firstWhere((candidate) => candidate >= rough);
    return ChartScale(
      maximum: (target / step).ceil() * step,
      interval: step,
    );
  }

  final double maximum;
  final double interval;
}
