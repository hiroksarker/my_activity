import 'dart:math';

import '../models/wellness_checkin.dart';
import 'training_load.dart';

enum ReadinessBand {
  high,
  moderate,
  low;

  String get label => switch (this) {
        ReadinessBand.high => 'Ready to push',
        ReadinessBand.moderate => 'Train smart',
        ReadinessBand.low => 'Recover today',
      };

  String get advice => switch (this) {
        ReadinessBand.high =>
          'Good day for a key session: intervals, a long run or heavy lifts.',
        ReadinessBand.moderate =>
          'Keep it aerobic or technical. Skip max efforts today.',
        ReadinessBand.low =>
          'Rest, mobility or an easy 20 to 30 minute walk or spin. Prioritise '
              'sleep, food and water.',
      };
}

class ReadinessResult {
  /// 0 to 100.
  final int score;
  final ReadinessBand band;

  /// The factors that pulled the score down most, worst first.
  final List<String> limiters;

  /// Resting heart rate baseline used (average of earlier check-ins).
  final double? restingHrBaseline;

  const ReadinessResult({
    required this.score,
    required this.band,
    required this.limiters,
    this.restingHrBaseline,
  });
}

/// Daily readiness from the morning check-in, the resting heart-rate trend,
/// training load and travel. Computed on the device; it is guidance for
/// training, not a medical assessment.
class ReadinessCalculator {
  ReadinessCalculator._();

  static double _scale(int v) => (v - 1) / 4;

  static ReadinessResult? calculate({
    required WellnessCheckIn? today,
    List<WellnessCheckIn> history = const [],
    TrainingLoadSummary? load,
    int jetLagDaysLeft = 0,
  }) {
    if (today == null) return null;

    // component name -> (score 0..1, weight)
    final parts = <String, (double, double)>{};

    final sleepAmount = min(today.sleepHours / 8, 1.0);
    parts['Short or poor sleep'] =
        (0.5 * sleepAmount + 0.5 * _scale(today.sleepQuality), 0.30);
    parts['Low energy'] = (_scale(today.energy), 0.15);
    parts['Muscle soreness'] = (_scale(today.freshness), 0.20);
    parts['High stress'] = (_scale(today.calm), 0.15);

    double? baseline;
    final earlier = history
        .where((c) => c.date.isBefore(today.date) && c.restingHeartRate != null)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final rhr = today.restingHeartRate;
    if (rhr != null && earlier.length >= 3) {
      final recent = earlier.take(7).map((c) => c.restingHeartRate!);
      baseline = recent.reduce((a, b) => a + b) / recent.length;
      // Every beat above baseline costs 10%; at or below baseline is full marks.
      final diff = rhr - baseline;
      parts['Resting heart rate above normal'] =
          ((1 - diff / 10).clamp(0.0, 1.0), 0.10);
    }

    final zone = load?.zone;
    if (zone != null && zone != LoadZone.building) {
      final s = switch (zone) {
        LoadZone.sweetSpot => 1.0,
        LoadZone.undertraining => 0.9,
        LoadZone.caution => 0.5,
        LoadZone.highRisk => 0.2,
        LoadZone.building => 1.0,
      };
      parts['Training load spike'] = (s, 0.10);
    }

    final totalWeight = parts.values.fold<double>(0, (a, p) => a + p.$2);
    var score = parts.values.fold<double>(0, (a, p) => a + p.$1 * p.$2) /
        totalWeight *
        100;

    final limiters = parts.entries
        .where((e) => e.value.$1 < 0.6)
        .toList()
      ..sort((a, b) => a.value.$1.compareTo(b.value.$1));
    final reasons = limiters.map((e) => e.key).toList();

    if (jetLagDaysLeft > 0) {
      score -= min(jetLagDaysLeft * 5, 15);
      reasons.add('Body clock still adjusting to travel');
    }

    final rounded = score.round().clamp(0, 100);
    final band = rounded >= 75
        ? ReadinessBand.high
        : rounded >= 50
            ? ReadinessBand.moderate
            : ReadinessBand.low;

    return ReadinessResult(
      score: rounded,
      band: band,
      limiters: reasons,
      restingHrBaseline: baseline,
    );
  }
}
