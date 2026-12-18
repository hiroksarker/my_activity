import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/health/models/wellness_checkin.dart';
import 'package:my_activity/features/health/models/workout.dart';
import 'package:my_activity/features/health/providers/health_provider.dart';
import 'package:my_activity/features/health/screens/health_screen.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _db() => databaseFactoryFfi.openDatabase(inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) => HealthProvider.createTables(db),
    ));

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 12, 18, 8);

  test('saves and reloads workouts, check-ins, water and travel', () async {
    final db = await _db();
    final p = HealthProvider(db, clock: () => now);
    await p.initialized;

    await p.addWorkout(
        date: now, sport: SportType.football, durationMinutes: 90, rpe: 7);
    await p.saveCheckIn(WellnessCheckIn(
        date: now,
        sleepHours: 7,
        sleepQuality: 4,
        energy: 4,
        freshness: 3,
        calm: 4,
        restingHeartRate: 55));
    await p.addWater(500);
    await p.addWater(250);
    await p.setWeight(80);
    await p.setActiveTravel(ActiveTravel(
        name: 'London', arrival: now, timeDifferenceHours: -6));

    final again = HealthProvider(db, clock: () => now);
    await again.initialized;
    expect(again.workouts.single.load, 630);
    expect(again.todayCheckIn?.restingHeartRate, 55);
    expect(again.waterTodayMl, 750);
    expect(again.weightKg, 80);
    expect(again.activeTravel?.name, 'London');
    expect(again.jetLagDaysLeft, 4);
    expect(again.readiness, isNotNull);
    // 80 kg x 35 + 90 min training at 500 ml/h.
    expect(again.hydrationTarget().totalMl, 3550);

    // Editing the check-in replaces it instead of adding a second one.
    await again.saveCheckIn(WellnessCheckIn(
        date: now,
        sleepHours: 9,
        sleepQuality: 5,
        energy: 5,
        freshness: 5,
        calm: 5));
    expect(again.checkIns.length, 1);

    await again.deleteWorkout(again.workouts.single.id);
    await again.setActiveTravel(null);
    expect(again.workouts, isEmpty);
    expect(again.jetLagDaysLeft, 0);

    final third = HealthProvider(db, clock: () => now);
    await third.initialized;
    expect(third.activeTravel, isNull);
    await db.close();
  });

  test('water resets on a new day', () async {
    final db = await _db();
    var clock = now;
    final p = HealthProvider(db, clock: () => clock);
    await p.initialized;
    await p.addWater(1000);
    clock = now.add(const Duration(days: 1));
    expect(p.waterTodayMl, 0);
    await p.addWater(250);
    expect(p.waterTodayMl, 250);
    await db.close();
  });

  test('ignores impossible body weights', () async {
    final db = await _db();
    final p = HealthProvider(db, clock: () => now);
    await p.initialized;
    await p.setWeight(5);
    expect(p.weightKg, 70);
    await db.close();
  });

  testWidgets('Health screen: check-in shows a readiness score',
      (tester) async {
    final db = await tester.runAsync(_db);
    final p = HealthProvider(db!);
    await tester.runAsync(() => p.initialized);

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: const MaterialApp(home: HealthScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Start check-in'), findsOneWidget);
    expect(find.text('Hydration'), findsOneWidget);

    await tester.runAsync(() => p.saveCheckIn(WellnessCheckIn(
        date: DateTime.now(),
        sleepHours: 8,
        sleepQuality: 5,
        energy: 5,
        freshness: 5,
        calm: 5)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('readiness_score')), findsOneWidget);
    expect(find.text('Ready to push'), findsOneWidget);

    await tester.tap(find.text('Training'));
    await tester.pumpAndSettle();
    expect(find.text('Building baseline'), findsOneWidget);
    expect(find.text('Log session'), findsOneWidget);

    await tester.tap(find.text('Travel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('jetlag_summary')), findsOneWidget);
    expect(find.textContaining('6 zones west'), findsOneWidget);

    await tester.runAsync(db.close);
  });
}
