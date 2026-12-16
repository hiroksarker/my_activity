import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/core/storage/secure_database.dart';
import 'package:my_activity/features/budgets/db/budgets_database.dart';
import 'package:my_activity/features/budgets/models/expense.dart';
import 'package:my_activity/features/budgets/models/itinerary_item.dart';
import 'package:my_activity/features/budgets/models/trip.dart';
import 'package:my_activity/features/budgets/models/trip_budget_summary.dart';
import 'package:my_activity/features/budgets/providers/expense_provider.dart';
import 'package:my_activity/features/budgets/providers/itinerary_provider.dart';
import 'package:my_activity/features/budgets/providers/trip_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Trip _trip({double totalBudget = 1000, double? budget, String currency = 'USD'}) =>
    Trip(
      name: 'Cox\'s Bazar',
      startDate: DateTime(2026, 12, 20),
      endDate: DateTime(2026, 12, 24),
      destinations: const ['Cox\'s Bazar'],
      totalBudget: totalBudget,
      baseCurrency: currency,
      notes: '',
      members: const [],
      budget: budget,
      travelers: const ['Hirok'],
    );

Expense _expense(int tripId, double amount, {String currency = 'USD'}) => Expense(
      tripId: tripId,
      category: 'Food',
      amount: amount,
      date: DateTime(2026, 12, 21),
      currency: currency,
      notes: '',
      paidBy: 'Self',
      sharedWith: const [],
      isSettled: false,
    );

void main() {
  group('models', () {
    test('copyWith keeps budget and travelers', () {
      final edited = _trip(budget: 500).copyWith(name: 'Sylhet');
      expect(edited.budget, 500);
      expect(edited.travelers, ['Hirok']);
    });

    test('fromMap survives missing lists and integer amounts', () {
      final trip = Trip.fromMap({
        'id': 1,
        'name': 'Old',
        'startDate': '2026-01-01T00:00:00.000',
        'endDate': '2026-01-02T00:00:00.000',
        'destinations': null,
        'totalBudget': 300,
        'baseCurrency': 'BDT',
        'members': null,
        'travelers': null,
      });
      expect(trip.destinations, isEmpty);
      expect(trip.totalBudget, 300.0);
      expect(trip.effectiveBudget, 300.0);
    });

    test('effective budget falls back to the overview budget field', () {
      expect(_trip(totalBudget: 0, budget: 250).effectiveBudget, 250);
    });

    test('budget summary counts only the trip currency', () {
      final summary = TripBudgetSummary.from(_trip(totalBudget: 100), [
        _expense(1, 60),
        _expense(1, 70),
        _expense(1, 999, currency: 'EUR'),
      ]);
      expect(summary.spent, 130);
      expect(summary.isOverBudget, isTrue);
      expect(summary.remaining, -30);
      expect(summary.otherCurrencyCount, 1);
    });

    test('time slots sort by clock time, not text', () {
      expect(ItineraryItem.parseMinutes('09:30 AM'), 570);
      expect(ItineraryItem.parseMinutes('12:15 AM'), 15);
      expect(ItineraryItem.parseMinutes('12:00 PM'), 720);
      expect(ItineraryItem.parseMinutes('01:00 PM'), 780);
      expect(ItineraryItem.parseMinutes('bad'), -1);
    });
  });

  group('database', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      SecureDatabase.testFactory = databaseFactoryFfi;
    });

    tearDownAll(() => SecureDatabase.testFactory = null);

    setUp(() async {
      final dir = await getDatabasesPath();
      await BudgetsDatabase.instance.close();
      await databaseFactory.deleteDatabase('$dir/budgets.db');
      await databaseFactory.deleteDatabase('$dir/itinerary.db');
    });

    test('deleting a trip removes its expenses and itinerary', () async {
      final trips = TripProvider();
      await trips.addTrip(_trip());
      final tripId = trips.trips.single.id!;

      final expenses = ExpenseProvider();
      await expenses.addExpense(_expense(tripId, 20));
      final itinerary = ItineraryProvider();
      await itinerary.addItineraryItem(ItineraryItem(
        id: 1,
        tripId: tripId,
        activity: 'Beach',
        date: '',
        time: '09:00 AM',
        notes: 'Swim',
      ));

      await trips.deleteTrip(tripId);

      final db = await BudgetsDatabase.instance.database;
      expect(await db.query('expenses'), isEmpty);
      await itinerary.loadItinerary(tripId);
      expect(itinerary.items, isEmpty);
    });

    test('itinerary rename and delete act on the whole activity', () async {
      final itinerary = ItineraryProvider();
      for (final (id, time) in [(1, '01:00 PM'), (2, '09:00 AM'), (3, ItineraryItem.placeholderTime)]) {
        await itinerary.addItineraryItem(ItineraryItem(
            id: id, tripId: 7, activity: 'Tour', date: '', time: time, notes: 'x'));
      }
      expect(itinerary.items.map((i) => i.time).toList(),
          [ItineraryItem.placeholderTime, '09:00 AM', '01:00 PM']);

      await itinerary.renameActivity(7, 'Tour', 'City tour');
      expect(itinerary.items.every((i) => i.activity == 'City tour'), isTrue);

      await itinerary.deleteActivity(7, 'City tour');
      expect(itinerary.items, isEmpty);
    });
  });
}
