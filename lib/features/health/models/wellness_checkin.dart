/// A short morning check-in, one per day.
///
/// Scales are 1 (worst) to 5 (best) so a higher number is always better:
/// sleep quality, energy, muscle freshness (5 = no soreness) and calm
/// (5 = no stress). This follows the athlete wellness questionnaires used
/// by sports teams (e.g. McLean et al. 2010).
class WellnessCheckIn {
  /// Day of the check-in (time part is ignored).
  final DateTime date;
  final double sleepHours;
  final int sleepQuality;
  final int energy;
  final int freshness;
  final int calm;
  final int? restingHeartRate;
  final String notes;

  WellnessCheckIn({
    required DateTime date,
    required this.sleepHours,
    required this.sleepQuality,
    required this.energy,
    required this.freshness,
    required this.calm,
    this.restingHeartRate,
    this.notes = '',
  }) : date = DateTime(date.year, date.month, date.day);

  /// Key used as the primary key: `yyyy-MM-dd`.
  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String get key => dayKey(date);

  Map<String, dynamic> toMap() => {
        'day': key,
        'sleepHours': sleepHours,
        'sleepQuality': sleepQuality,
        'energy': energy,
        'freshness': freshness,
        'calm': calm,
        'restingHeartRate': restingHeartRate,
        'notes': notes,
      };

  static int _scale(Object? v) => ((v as num?)?.toInt() ?? 3).clamp(1, 5);

  factory WellnessCheckIn.fromMap(Map<String, dynamic> map) => WellnessCheckIn(
        date: DateTime.parse(map['day'] as String),
        sleepHours: (map['sleepHours'] as num?)?.toDouble() ?? 0,
        sleepQuality: _scale(map['sleepQuality']),
        energy: _scale(map['energy']),
        freshness: _scale(map['freshness']),
        calm: _scale(map['calm']),
        restingHeartRate: (map['restingHeartRate'] as num?)?.toInt(),
        notes: map['notes'] as String? ?? '',
      );
}
