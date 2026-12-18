import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/wellness_checkin.dart';
import '../models/workout.dart';
import '../services/hydration.dart';
import '../services/jet_lag_planner.dart';
import '../services/readiness.dart';
import '../services/training_load.dart';

/// The trip whose time-zone change the athlete is adapting to.
class ActiveTravel {
  final String name;
  final DateTime arrival;
  final int timeDifferenceHours;

  const ActiveTravel({
    required this.name,
    required this.arrival,
    required this.timeDifferenceHours,
  });

  JetLagPlan get plan =>
      JetLagPlanner.plan(timeDifferenceHours: timeDifferenceHours);
}

/// Training log, wellness check-ins and travel adaptation. Everything lives
/// in the app's encrypted database, on the device only.
class HealthProvider extends ChangeNotifier {
  HealthProvider(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now {
    initialized = load();
  }

  final Database _db;
  final DateTime Function() _clock;
  final _log = Logger();
  final _uuid = const Uuid();

  late final Future<void> initialized;

  List<Workout> _workouts = [];
  List<WellnessCheckIn> _checkIns = [];
  double _weightKg = 70;
  ActiveTravel? _travel;
  String? _error;

  List<Workout> get workouts => List.unmodifiable(_workouts);
  List<WellnessCheckIn> get checkIns => List.unmodifiable(_checkIns);
  double get weightKg => _weightKg;
  ActiveTravel? get activeTravel => _travel;
  String? get error => _error;

  DateTime get _today {
    final n = _clock();
    return DateTime(n.year, n.month, n.day);
  }

  static Future<void> createTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS workouts (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        sport TEXT NOT NULL,
        durationMinutes INTEGER NOT NULL,
        rpe INTEGER NOT NULL,
        distanceKm REAL,
        avgHeartRate INTEGER,
        notes TEXT
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_workouts_date ON workouts(date)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS wellness_checkins (
        day TEXT PRIMARY KEY,
        sleepHours REAL NOT NULL,
        sleepQuality INTEGER NOT NULL,
        energy INTEGER NOT NULL,
        freshness INTEGER NOT NULL,
        calm INTEGER NOT NULL,
        restingHeartRate INTEGER,
        notes TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS water_log (
        day TEXT PRIMARY KEY,
        ml INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS health_settings (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');
  }

  Future<void> load() async {
    try {
      final w = await _db.query('workouts', orderBy: 'date DESC');
      _workouts = w.map(Workout.fromMap).toList();
      final c = await _db.query('wellness_checkins', orderBy: 'day DESC');
      _checkIns = c.map(WellnessCheckIn.fromMap).toList();
      final water = await _db.query('water_log',
          where: 'day = ?', whereArgs: [WellnessCheckIn.dayKey(_today)]);
      _waterToday =
          water.isEmpty ? 0 : (water.first['ml'] as num).toInt();
      _waterDay = WellnessCheckIn.dayKey(_today);
      final s = await _db.query('health_settings');
      final settings = {
        for (final row in s) row['key'] as String: row['value'] as String?
      };
      _weightKg = double.tryParse(settings['weightKg'] ?? '') ?? 70;
      final arrival = DateTime.tryParse(settings['travelArrival'] ?? '');
      final diff = int.tryParse(settings['travelDiff'] ?? '');
      _travel = arrival != null && diff != null
          ? ActiveTravel(
              name: settings['travelName'] ?? 'Trip',
              arrival: arrival,
              timeDifferenceHours: diff,
            )
          : null;
      _error = null;
    } catch (e) {
      _log.e('Could not load health data', error: e);
      _error = 'Could not load your health data';
    }
    notifyListeners();
  }

  // ---- Workouts -----------------------------------------------------------

  Future<Workout> addWorkout({
    required DateTime date,
    required SportType sport,
    required int durationMinutes,
    required int rpe,
    double? distanceKm,
    int? avgHeartRate,
    String notes = '',
  }) async {
    final w = Workout(
      id: _uuid.v4(),
      date: date,
      sport: sport,
      durationMinutes: durationMinutes,
      rpe: rpe,
      distanceKm: distanceKm,
      avgHeartRate: avgHeartRate,
      notes: notes,
    );
    await _db.insert('workouts', w.toMap());
    _workouts = [w, ..._workouts]..sort((a, b) => b.date.compareTo(a.date));
    notifyListeners();
    return w;
  }

  Future<void> deleteWorkout(String id) async {
    await _db.delete('workouts', where: 'id = ?', whereArgs: [id]);
    _workouts = _workouts.where((w) => w.id != id).toList();
    notifyListeners();
  }

  List<Workout> workoutsOn(DateTime day) => _workouts
      .where((w) =>
          w.date.year == day.year &&
          w.date.month == day.month &&
          w.date.day == day.day)
      .toList();

  TrainingLoadSummary get loadSummary =>
      TrainingLoadCalculator.summarize(_workouts, today: _clock());

  // ---- Wellness -----------------------------------------------------------

  WellnessCheckIn? get todayCheckIn {
    final key = WellnessCheckIn.dayKey(_today);
    for (final c in _checkIns) {
      if (c.key == key) return c;
    }
    return null;
  }

  Future<void> saveCheckIn(WellnessCheckIn checkIn) async {
    await _db.insert('wellness_checkins', checkIn.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    _checkIns = [
      checkIn,
      ..._checkIns.where((c) => c.key != checkIn.key),
    ]..sort((a, b) => b.date.compareTo(a.date));
    notifyListeners();
  }

  int get waterTodayMl =>
      _waterDay == WellnessCheckIn.dayKey(_today) ? _waterToday : 0;
  int _waterToday = 0;
  String? _waterDay;

  /// Logs a drink (or removes one with a negative amount) for today.
  Future<void> addWater(int ml) async {
    _waterToday = (waterTodayMl + ml).clamp(0, 20000);
    _waterDay = WellnessCheckIn.dayKey(_today);
    await _db.insert(
      'water_log',
      {'day': WellnessCheckIn.dayKey(_today), 'ml': _waterToday},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyListeners();
  }

  int get jetLagDaysLeft {
    final t = _travel;
    if (t == null) return 0;
    return t.plan.daysLeftOn(_today, t.arrival);
  }

  ReadinessResult? get readiness => ReadinessCalculator.calculate(
        today: todayCheckIn,
        history: _checkIns,
        load: loadSummary,
        jetLagDaysLeft: jetLagDaysLeft,
      );

  HydrationTarget hydrationTarget({double? temperatureC, double flightHours = 0}) {
    final minutes =
        workoutsOn(_today).fold<int>(0, (a, w) => a + w.durationMinutes);
    return HydrationPlanner.target(
      weightKg: _weightKg,
      trainingMinutes: minutes,
      temperatureC: temperatureC,
      flightHours: flightHours,
    );
  }

  // ---- Settings -----------------------------------------------------------

  Future<void> _set(String key, String? value) => _db.insert(
        'health_settings',
        {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<void> setWeight(double kg) async {
    if (kg < 25 || kg > 250) return;
    _weightKg = kg;
    await _set('weightKg', kg.toString());
    notifyListeners();
  }

  Future<void> setActiveTravel(ActiveTravel? travel) async {
    _travel = travel;
    if (travel == null) {
      await _db.delete('health_settings',
          where: 'key IN (?, ?, ?)',
          whereArgs: ['travelName', 'travelArrival', 'travelDiff']);
    } else {
      await _set('travelName', travel.name);
      await _set('travelArrival', travel.arrival.toIso8601String());
      await _set('travelDiff', travel.timeDifferenceHours.toString());
    }
    notifyListeners();
  }
}
