import 'dart:math' as math;

/// "Round" axis division: step size 1, 2, or 5 times a power of ten.
class ChartScale {
  const ChartScale({required this.maximum, required this.interval});

  factory ChartScale.forMaximum(int highest) {
    // Some headroom; with all zeros, a valid axis remains.
    final target = math.max(highest * 1.08, 10);
    final rough = target / 4;
    final magnitude = math
        .pow(10, (math.log(rough) / math.ln10).floor())
        .toDouble();
    final step = [1, 2, 5, 10]
        .map((factor) => factor * magnitude)
        .firstWhere((candidate) => candidate >= rough);
    return ChartScale(maximum: (target / step).ceil() * step, interval: step);
  }

  final double maximum;
  final double interval;
}
