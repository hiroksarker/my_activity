/// Sports a session can be logged as. `other` keeps free-text sports.
enum SportType {
  running,
  cycling,
  swimming,
  football,
  cricket,
  badminton,
  gym,
  hiit,
  yoga,
  walking,
  hiking,
  other;

  String get label => switch (this) {
        SportType.running => 'Running',
        SportType.cycling => 'Cycling',
        SportType.swimming => 'Swimming',
        SportType.football => 'Football',
        SportType.cricket => 'Cricket',
        SportType.badminton => 'Badminton',
        SportType.gym => 'Strength / gym',
        SportType.hiit => 'HIIT',
        SportType.yoga => 'Yoga / mobility',
        SportType.walking => 'Walking',
        SportType.hiking => 'Hiking',
        SportType.other => 'Other',
      };

  static SportType parse(String? value) => SportType.values.firstWhere(
        (s) => s.name == value,
        orElse: () => SportType.other,
      );
}

/// One training session.
///
/// Intensity is the session RPE (rate of perceived exertion, 1 to 10, asked
/// about 30 minutes after the session). The session's training load is
/// `duration in minutes x RPE` (Foster's session-RPE method), which works for
/// every sport without a heart-rate strap.
class Workout {
  final String id;
  final DateTime date;
  final SportType sport;
  final int durationMinutes;
  final int rpe;
  final double? distanceKm;
  final int? avgHeartRate;
  final String notes;

  Workout({
    required this.id,
    required this.date,
    required this.sport,
    required this.durationMinutes,
    required this.rpe,
    this.distanceKm,
    this.avgHeartRate,
    this.notes = '',
  })  : assert(durationMinutes > 0),
        assert(rpe >= 1 && rpe <= 10);

  /// Session load in arbitrary units (AU).
  int get load => durationMinutes * rpe;

  /// Pace in minutes per km, for distance sports.
  double? get paceMinPerKm {
    final d = distanceKm;
    if (d == null || d <= 0) return null;
    return durationMinutes / d;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'sport': sport.name,
        'durationMinutes': durationMinutes,
        'rpe': rpe,
        'distanceKm': distanceKm,
        'avgHeartRate': avgHeartRate,
        'notes': notes,
      };

  factory Workout.fromMap(Map<String, dynamic> map) => Workout(
        id: map['id'] as String,
        date: DateTime.parse(map['date'] as String),
        sport: SportType.parse(map['sport'] as String?),
        durationMinutes: (map['durationMinutes'] as num).toInt(),
        rpe: ((map['rpe'] as num).toInt()).clamp(1, 10),
        distanceKm: (map['distanceKm'] as num?)?.toDouble(),
        avgHeartRate: (map['avgHeartRate'] as num?)?.toInt(),
        notes: map['notes'] as String? ?? '',
      );
}
