/// Daily water target with a line-by-line explanation.
class HydrationTarget {
  final int totalMl;
  final List<String> breakdown;

  const HydrationTarget(this.totalMl, this.breakdown);
}

/// A practical fluid target. Starting point is about 35 ml per kg of body
/// weight, plus sweat losses from training (roughly 0.5 to 1 litre per hour,
/// more in heat) and dry aircraft cabins. Guidance only: thirst and urine
/// colour are still the best day-to-day check.
class HydrationPlanner {
  HydrationPlanner._();

  static int _round50(double ml) => (ml / 50).round() * 50;

  static HydrationTarget target({
    required double weightKg,
    int trainingMinutes = 0,
    double? temperatureC,
    double flightHours = 0,
  }) {
    final lines = <String>[];
    final base = weightKg * 35;
    lines.add('Base: ${_round50(base)} ml (35 ml x ${weightKg.round()} kg)');
    var total = base;

    if (trainingMinutes > 0) {
      final hot = (temperatureC ?? 20) >= 27;
      final perHour = hot ? 750 : 500;
      final extra = trainingMinutes / 60 * perHour;
      total += extra;
      lines.add('Training: +${_round50(extra)} ml ($trainingMinutes min'
          '${hot ? ', hot weather' : ''})');
    }

    final t = temperatureC;
    if (t != null && t >= 25) {
      final extra = t >= 30 ? 750.0 : 400.0;
      total += extra;
      lines.add('Heat: +${extra.round()} ml (${t.round()}°C today)');
    }

    if (flightHours > 0) {
      final extra = flightHours * 250;
      total += extra;
      lines.add('Flight: +${_round50(extra)} ml '
          '(${flightHours.toStringAsFixed(flightHours % 1 == 0 ? 0 : 1)} h in a dry cabin)');
    }

    return HydrationTarget(_round50(total), lines);
  }
}
