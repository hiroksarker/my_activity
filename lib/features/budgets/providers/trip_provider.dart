import 'package:flutter/material.dart';
import '../models/trip.dart';
import '../db/budgets_database.dart';
import 'itinerary_provider.dart';

class TripProvider with ChangeNotifier {
  List<Trip> _trips = [];

  List<Trip> get trips => _trips;

  Future<void> loadTrips() async {
    final db = await BudgetsDatabase.instance.database;
    final maps = await db.query('trips', orderBy: 'startDate DESC');
    _trips = maps.map((map) => Trip.fromMap(map)).toList();
    notifyListeners();
  }

  Future<void> addTrip(Trip trip) async {
    final db = await BudgetsDatabase.instance.database;
    await db.insert('trips', trip.toMap());
    await loadTrips();
  }

  Future<void> updateTrip(Trip trip) async {
    final db = await BudgetsDatabase.instance.database;
    await db.update(
      'trips',
      trip.toMap(),
      where: 'id = ?',
      whereArgs: [trip.id],
    );
    await loadTrips();
  }

  /// Deletes a trip and everything that belongs to it.
  Future<void> deleteTrip(int id) async {
    final db = await BudgetsDatabase.instance.database;
    await db.transaction((txn) async {
      for (final table in const [
        'expenses',
        'documents',
        'itinerary_items',
        'packing_items',
        'journal_entries',
        'trip_info',
        'gallery_photos',
      ]) {
        await txn.delete(table, where: 'tripId = ?', whereArgs: [id]);
      }
      await txn.delete('trips', where: 'id = ?', whereArgs: [id]);
    });
    // The itinerary tab keeps its rows in a separate database.
    await ItineraryProvider.deleteForTrip(id);
    await loadTrips();
  }

  Trip? getTripById(int id) {
    try {
      return _trips.firstWhere((trip) => trip.id == id);
    } catch (_) {
      return null;
    }
  }
}
