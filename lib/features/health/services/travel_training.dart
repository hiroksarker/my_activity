import 'readiness.dart';

class TravelWorkout {
  final String name;
  final int minutes;
  final String when;
  final List<String> exercises;

  const TravelWorkout({
    required this.name,
    required this.minutes,
    required this.when,
    required this.exercises,
  });
}

/// No-equipment sessions that fit a hotel room, a park or an airport gate.
class TravelTraining {
  TravelTraining._();

  static const recovery = TravelWorkout(
    name: 'Flight recovery flow',
    minutes: 15,
    when: 'After a flight, or on a low-readiness day',
    exercises: [
      '2 min easy march or walk in place',
      '10 hip flexor stretches per side',
      '10 cat-cow',
      '10 world\'s greatest stretch per side',
      '30 s calf stretch per side (against a wall)',
      '20 ankle pumps and 10 deep breaths lying with legs up a wall',
    ],
  );

  static const maintain = TravelWorkout(
    name: 'Hotel room strength circuit',
    minutes: 25,
    when: 'Moderate readiness: keep fitness ticking over',
    exercises: [
      '3 rounds, 40 s work / 20 s rest:',
      'Squats (or split squats on a chair)',
      'Push-ups (feet on bed to make harder)',
      'Glute bridges, single leg',
      'Plank with shoulder taps',
      'Reverse lunges',
      'Side plank, 20 s per side',
    ],
  );

  static const push = TravelWorkout(
    name: 'Bodyweight HIIT',
    minutes: 30,
    when: 'High readiness and body clock adapted',
    exercises: [
      '5 min warm-up: jog in place, leg swings, arm circles',
      '8 rounds of 20 s hard / 40 s easy:',
      'Burpees, jump squats, mountain climbers, skater jumps (rotate)',
      'Or outdoors: 8 x 30 s hill or stair sprints, walk back down',
      '5 min easy cool-down and stretching',
    ],
  );

  /// Best session for today's readiness, softened while jet-lagged.
  static TravelWorkout pick(ReadinessBand? band, {bool jetLagged = false}) {
    if (band == ReadinessBand.low) return recovery;
    if (jetLagged) return band == ReadinessBand.high ? maintain : recovery;
    if (band == ReadinessBand.high) return push;
    return maintain;
  }

  static const all = [recovery, maintain, push];
}
