import 'dart:math';

enum TravelDirection { none, east, west }

class JetLagStep {
  /// Day relative to arrival: negative = before departure, 0 = travel day.
  final int day;
  final String title;
  final String detail;

  const JetLagStep(this.day, this.title, this.detail);

  String get dayLabel {
    if (day == 0) return 'Travel day';
    if (day < 0) return '${-day} day${day == -1 ? '' : 's'} before';
    return 'Day $day after arrival';
  }
}

class JetLagPlan {
  /// Hours the body clock has to move (after choosing the shorter way).
  final int shiftHours;
  final TravelDirection direction;

  /// Rough days until the body clock catches up.
  final int adaptationDays;

  /// Days after arrival to avoid max-intensity training.
  final int easyTrainingDays;
  final List<JetLagStep> steps;

  const JetLagPlan({
    required this.shiftHours,
    required this.direction,
    required this.adaptationDays,
    required this.easyTrainingDays,
    required this.steps,
  });

  /// Days of adaptation still left on [date], given the [arrival] date.
  int daysLeftOn(DateTime date, DateTime arrival) {
    final d = DateTime(date.year, date.month, date.day);
    final a = DateTime(arrival.year, arrival.month, arrival.day);
    if (d.isBefore(a)) return 0;
    final since = DateTime.utc(d.year, d.month, d.day)
        .difference(DateTime.utc(a.year, a.month, a.day))
        .inDays;
    return max(adaptationDays - since, 0);
  }
}

/// Jet-lag plan for athletes, from the time-zone difference.
///
/// Rates follow the sports-science consensus that the body clock adapts
/// about 1 hour a day after flying east and about 1.5 hours a day after
/// flying west (Waterhouse et al., Lancet 2007; Janse van Rensburg et al.,
/// BJSM 2021). Light timing is the main lever: morning light pulls the clock
/// earlier (helps eastward), evening light pushes it later (helps westward).
class JetLagPlanner {
  JetLagPlanner._();

  static String _clock(int minutesOfDay) {
    final m = ((minutesOfDay % 1440) + 1440) % 1440;
    final h = m ~/ 60;
    final mm = (m % 60).toString().padLeft(2, '0');
    return '${h.toString().padLeft(2, '0')}:$mm';
  }

  /// [timeDifferenceHours] is destination time minus home time
  /// (Dhaka to London in winter: -6; Dhaka to Tokyo: +3).
  /// [bedtimeMinutes] and [wakeMinutes] are the usual home bedtime and
  /// wake time as minutes after midnight.
  static JetLagPlan plan({
    required int timeDifferenceHours,
    int bedtimeMinutes = 23 * 60,
    int wakeMinutes = 7 * 60,
  }) {
    // Normalise to -12..+12; a 14 h "east" shift is easier as a 10 h west one.
    var diff = timeDifferenceHours % 24;
    if (diff > 12) diff -= 24;
    final shift = diff.abs();

    if (shift < 3) {
      return JetLagPlan(
        shiftHours: shift,
        direction: TravelDirection.none,
        adaptationDays: 0,
        easyTrainingDays: shift == 0 ? 0 : 1,
        steps: const [
          JetLagStep(0, 'Little or no jet lag',
              'Fewer than 3 time zones. Switch to local meal and sleep times '
                  'straight away. Travel fatigue from the trip itself still '
                  'counts: keep the first session easy.'),
        ],
      );
    }

    final east = diff > 0;
    final direction = east ? TravelDirection.east : TravelDirection.west;
    final rate = east ? 1.0 : 1.5;
    final adaptation = (shift / rate).ceil();
    final easyDays = max(1, (adaptation / 2).ceil());
    final steps = <JetLagStep>[];

    // Pre-adjust up to 3 days, 1 hour a day, never more than the shift.
    final preDays = min(3, shift);
    for (var i = preDays; i >= 1; i--) {
      final moved = preDays - i + 1;
      final delta = (east ? -moved : moved) * 60;
      steps.add(JetLagStep(
        -i,
        east ? 'Go to bed $moved h earlier' : 'Go to bed $moved h later',
        'Bed at ${_clock(bedtimeMinutes + delta)}, up at '
            '${_clock(wakeMinutes + delta)}. '
            '${east ? 'Get bright light soon after waking and dim the lights in the evening.' : 'Get bright light in the evening and keep mornings dim.'}',
      ));
    }

    steps.add(const JetLagStep(
      0,
      'Set your watch to destination time',
      'On board, eat and sleep on destination time. Drink about 250 ml of '
          'water per flight hour, go easy on alcohol and caffeine, and walk '
          'or stretch every 1 to 2 hours. Wear compression socks on long '
          'flights.',
    ));

    steps.add(JetLagStep(
      1,
      east ? 'Chase morning light' : 'Chase afternoon and evening light',
      east
          ? 'Get outside in the morning local time and avoid bright light in '
              'the late evening. If you must nap, keep it under 30 minutes and '
              'before 3 PM.'
          : 'Stay outdoors in the late afternoon and evening, and stay up '
              'until local bedtime. Avoid bright light very early in the '
              'morning.',
    ));

    steps.add(JetLagStep(
      1,
      'Train easy for $easyDays day${easyDays == 1 ? '' : 's'}',
      'Reaction time, strength and sprint power drop while the body clock is '
          'off. Do easy aerobic work, mobility and technique, ideally outdoors '
          'in daylight. Save intervals, heavy lifts and matches for day '
          '${easyDays + 1} or later.',
    ));

    steps.add(JetLagStep(
      adaptation,
      'Body clock adapted',
      'About $adaptation day${adaptation == 1 ? '' : 's'} for $shift time '
          'zones ${east ? 'east' : 'west'}. Plan important races or games '
          'from here if you can.',
    ));

    return JetLagPlan(
      shiftHours: shift,
      direction: direction,
      adaptationDays: adaptation,
      easyTrainingDays: easyDays,
      steps: steps,
    );
  }
}
