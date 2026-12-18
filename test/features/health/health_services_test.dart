import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/health/models/wellness_checkin.dart';
import 'package:my_activity/features/health/models/workout.dart';
import 'package:my_activity/features/health/services/hydration.dart';
import 'package:my_activity/features/health/services/jet_lag_planner.dart';
import 'package:my_activity/features/health/services/readiness.dart';
import 'package:my_activity/features/health/services/training_load.dart';
import 'package:my_activity/features/health/services/travel_training.dart';

Workout _w(DateTime d, int minutes, int rpe) => Workout(
      id: '${d.toIso8601String()}-$minutes',
      date: d,
      sport: SportType.running,
      durationMinutes: minutes,
      rpe: rpe,
    );

WellnessCheckIn _c(DateTime d,
        {double sleep = 8,
        int q = 5,
        int energy = 5,
        int fresh = 5,
        int calm = 5,
        int? rhr}) =>
    WellnessCheckIn(
      date: d,
      sleepHours: sleep,
      sleepQuality: q,
      energy: energy,
      freshness: fresh,
      calm: calm,
      restingHeartRate: rhr,
    );

void main() {
  final today = DateTime(2026, 12, 18, 9);

  group('Workout', () {
    test('load is minutes x RPE and pace is min/km', () {
      final w = Workout(
          id: 'a',
          date: today,
          sport: SportType.running,
          durationMinutes: 50,
          rpe: 6,
          distanceKm: 10);
      expect(w.load, 300);
      expect(w.paceMinPerKm, 5);
      final back = Workout.fromMap(w.toMap());
      expect(back.load, 300);
      expect(back.sport, SportType.running);
      expect(SportType.parse('nope'), SportType.other);
    });
  });

  group('TrainingLoadCalculator', () {
    test('needs about three weeks of history before giving a ratio', () {
      final s = TrainingLoadCalculator.summarize(
          [_w(today, 60, 5), _w(today.subtract(const Duration(days: 3)), 60, 5)],
          today: today);
      expect(s.acuteLoad, 600);
      expect(s.acwr, isNull);
      expect(s.zone, LoadZone.building);
    });

    test('steady training sits in the sweet spot', () {
      final ws = [
        for (var d = 0; d < 28; d += 2)
          _w(today.subtract(Duration(days: d)), 60, 5),
      ];
      final s = TrainingLoadCalculator.summarize(ws, today: today);
      expect(s.acwr, closeTo(1.0, 0.15));
      expect(s.zone, LoadZone.sweetSpot);
      expect(s.dailyLoads.length, 28);
      expect(s.dailyLoads.last, 300);
    });

    test('a big jump this week is flagged as injury risk', () {
      final ws = [
        for (var d = 7; d < 28; d += 3)
          _w(today.subtract(Duration(days: d)), 30, 4),
        for (var d = 0; d < 7; d++)
          _w(today.subtract(Duration(days: d)), 90, 8),
      ];
      final s = TrainingLoadCalculator.summarize(ws, today: today);
      expect(s.acwr, greaterThan(1.5));
      expect(s.zone, LoadZone.highRisk);
    });

    test('identical daily loads give high monotony', () {
      final ws = [
        for (var d = 0; d < 7; d++)
          _w(today.subtract(Duration(days: d)), 60, 5),
      ];
      final s = TrainingLoadCalculator.summarize(ws, today: today);
      expect(s.monotony, 10);
    });

    test('sessions outside the window are ignored', () {
      final s = TrainingLoadCalculator.summarize(
          [_w(today.subtract(const Duration(days: 40)), 60, 5)],
          today: today);
      expect(s.acuteLoad, 0);
      expect(s.chronicLoad, 0);
    });
  });

  group('ReadinessCalculator', () {
    test('no check-in means no score', () {
      expect(ReadinessCalculator.calculate(today: null), isNull);
    });

    test('a great night and fresh body is high readiness', () {
      final r = ReadinessCalculator.calculate(today: _c(today))!;
      expect(r.score, 100);
      expect(r.band, ReadinessBand.high);
      expect(r.limiters, isEmpty);
    });

    test('poor sleep and soreness drop readiness and are named', () {
      final r = ReadinessCalculator.calculate(
          today: _c(today, sleep: 4.5, q: 1, fresh: 1, energy: 2))!;
      expect(r.band, ReadinessBand.low);
      expect(r.limiters.first, anyOf('Short or poor sleep', 'Muscle soreness'));
      expect(r.limiters, contains('Low energy'));
    });

    test('resting HR well above baseline lowers the score', () {
      final history = [
        for (var d = 1; d <= 5; d++)
          _c(today.subtract(Duration(days: d)), rhr: 50),
      ];
      final normal = ReadinessCalculator.calculate(
          today: _c(today, rhr: 50), history: history)!;
      final high = ReadinessCalculator.calculate(
          today: _c(today, rhr: 62), history: history)!;
      expect(normal.restingHrBaseline, 50);
      expect(high.score, lessThan(normal.score));
      expect(high.limiters, contains('Resting heart rate above normal'));
    });

    test('jet lag takes points off and says why', () {
      final r = ReadinessCalculator.calculate(
          today: _c(today), jetLagDaysLeft: 4)!;
      expect(r.score, 85);
      expect(r.limiters, contains('Body clock still adjusting to travel'));
    });
  });

  group('HydrationPlanner', () {
    test('base is 35 ml per kg', () {
      expect(HydrationPlanner.target(weightKg: 70).totalMl, 2450);
    });

    test('training, heat and flights add water', () {
      final t = HydrationPlanner.target(
          weightKg: 70,
          trainingMinutes: 60,
          temperatureC: 31,
          flightHours: 4);
      // 2450 + 750 (hot training) + 750 (heat) + 1000 (flight)
      expect(t.totalMl, 4950);
      expect(t.breakdown.length, 4);
    });
  });

  group('JetLagPlanner', () {
    test('Dhaka to Tokyo (+3) is a short eastward shift', () {
      final p = JetLagPlanner.plan(timeDifferenceHours: 3);
      expect(p.direction, TravelDirection.east);
      expect(p.adaptationDays, 3);
      expect(p.steps.first.title, 'Go to bed 1 h earlier');
      expect(p.steps.first.day, -3);
    });

    test('Dhaka to London (-6) is westward and adapts faster per zone', () {
      final p = JetLagPlanner.plan(timeDifferenceHours: -6);
      expect(p.direction, TravelDirection.west);
      expect(p.adaptationDays, 4);
      expect(p.easyTrainingDays, 2);
      expect(p.steps.first.detail, startsWith('Bed at 00:00, up at 08:00'));
    });

    test('a +14 h shift is treated as 10 h west', () {
      final p = JetLagPlanner.plan(timeDifferenceHours: 14);
      expect(p.direction, TravelDirection.west);
      expect(p.shiftHours, 10);
    });

    test('under 3 zones needs no plan', () {
      final p = JetLagPlanner.plan(timeDifferenceHours: -2);
      expect(p.direction, TravelDirection.none);
      expect(p.adaptationDays, 0);
    });

    test('days left counts down from arrival', () {
      final p = JetLagPlanner.plan(timeDifferenceHours: 6);
      final arrival = DateTime(2026, 12, 10);
      expect(p.daysLeftOn(DateTime(2026, 12, 9), arrival), 0);
      expect(p.daysLeftOn(arrival, arrival), 6);
      expect(p.daysLeftOn(DateTime(2026, 12, 13), arrival), 3);
      expect(p.daysLeftOn(DateTime(2026, 12, 30), arrival), 0);
    });
  });

  test('travel workout follows readiness and jet lag', () {
    expect(TravelTraining.pick(ReadinessBand.low), TravelTraining.recovery);
    expect(TravelTraining.pick(ReadinessBand.high), TravelTraining.push);
    expect(TravelTraining.pick(ReadinessBand.high, jetLagged: true),
        TravelTraining.maintain);
    expect(TravelTraining.pick(null), TravelTraining.maintain);
  });
}
