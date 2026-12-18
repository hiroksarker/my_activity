import 'dart:math';

import '../models/workout.dart';

/// Where the acute:chronic workload ratio sits.
enum LoadZone {
  /// Not enough history yet (needs about three weeks of logging).
  building,
  undertraining,
  sweetSpot,
  caution,
  highRisk;

  String get label => switch (this) {
        LoadZone.building => 'Building baseline',
        LoadZone.undertraining => 'Detraining',
        LoadZone.sweetSpot => 'Sweet spot',
        LoadZone.caution => 'Ramping fast',
        LoadZone.highRisk => 'Injury risk',
      };

  String get advice => switch (this) {
        LoadZone.building =>
          'Log your sessions for 3 weeks to unlock load and injury-risk advice.',
        LoadZone.undertraining =>
          'This week is much lighter than your usual. Fine for a taper or rest '
              'week, otherwise add volume gradually.',
        LoadZone.sweetSpot =>
          'Your training is in balance with what your body is used to.',
        LoadZone.caution =>
          'This week is clearly harder than usual. Keep the next sessions '
              'easy or short.',
        LoadZone.highRisk =>
          'Load jumped more than 50% above your normal. Injury risk rises '
              'sharply here: take an easy day or rest.',
      };
}

/// Training-load summary for one day.
class TrainingLoadSummary {
  /// Load over the last 7 days (AU).
  final int acuteLoad;

  /// Average weekly load over the last 28 days (AU).
  final double chronicLoad;

  /// Acute:chronic workload ratio, null while the baseline is building.
  final double? acwr;

  /// Training monotony (mean / standard deviation of daily load, last 7 days).
  final double? monotony;

  /// Weekly strain = acute load x monotony.
  final double? strain;
  final LoadZone zone;

  /// Daily loads for the last [days] days, oldest first.
  final List<int> dailyLoads;

  const TrainingLoadSummary({
    required this.acuteLoad,
    required this.chronicLoad,
    required this.acwr,
    required this.monotony,
    required this.strain,
    required this.zone,
    required this.dailyLoads,
  });
}

/// Session-RPE training load maths (Foster 2001; Gabbett 2016).
class TrainingLoadCalculator {
  TrainingLoadCalculator._();

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Sum of load per calendar day for the [days] days ending on [end],
  /// oldest first.
  static List<int> dailyLoads(
    List<Workout> workouts, {
    required DateTime end,
    int days = 28,
  }) {
    final last = _day(end);
    final first = DateTime(last.year, last.month, last.day - (days - 1));
    final out = List<int>.filled(days, 0);
    for (final w in workouts) {
      final d = _day(w.date);
      if (d.isBefore(first) || d.isAfter(last)) continue;
      // Count calendar days, not 24h blocks, so DST changes don't shift days.
      final index = DateTime.utc(d.year, d.month, d.day)
          .difference(DateTime.utc(first.year, first.month, first.day))
          .inDays;
      out[index] += w.load;
    }
    return out;
  }

  static LoadZone zoneFor(double? acwr) {
    if (acwr == null) return LoadZone.building;
    if (acwr < 0.8) return LoadZone.undertraining;
    if (acwr <= 1.3) return LoadZone.sweetSpot;
    if (acwr <= 1.5) return LoadZone.caution;
    return LoadZone.highRisk;
  }

  static TrainingLoadSummary summarize(
    List<Workout> workouts, {
    DateTime? today,
  }) {
    final end = today ?? DateTime.now();
    final loads = dailyLoads(workouts, end: end, days: 28);
    final week = loads.sublist(21);
    final acute = week.fold<int>(0, (a, b) => a + b);
    final total = loads.fold<int>(0, (a, b) => a + b);
    final chronic = total / 4;

    // Only trust the ratio once there is history from at least 3 weeks ago.
    final firstLogged = loads.indexWhere((l) => l > 0);
    final hasBaseline = firstLogged != -1 && firstLogged <= 7 && chronic > 0;
    final acwr = hasBaseline ? acute / chronic : null;

    double? monotony;
    double? strain;
    if (acute > 0) {
      final mean = acute / 7;
      final variance =
          week.map((l) => pow(l - mean, 2)).fold<double>(0, (a, b) => a + b) /
              7;
      final sd = sqrt(variance);
      // Same load every day: monotony is effectively very high; cap it.
      monotony = sd == 0 ? 10 : min(mean / sd, 10);
      strain = acute * monotony;
    }

    return TrainingLoadSummary(
      acuteLoad: acute,
      chronicLoad: chronic,
      acwr: acwr,
      monotony: monotony,
      strain: strain,
      zone: zoneFor(acwr),
      dailyLoads: loads,
    );
  }
}
