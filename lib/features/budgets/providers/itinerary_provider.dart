import 'package:flutter/material.dart';
import '../models/itinerary_item.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../core/storage/secure_database.dart';

class ItineraryProvider with ChangeNotifier {
  List<ItineraryItem> _items = [];
  Database? _database;

  List<ItineraryItem> get items => _items;

  static Future<Database> _open() async => SecureDatabase.open(
        'itinerary.db',
        version: 1,
        onCreate: _create,
      );

  static Future<void> _create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE itinerary_items(
        id INTEGER PRIMARY KEY,
        tripId INTEGER NOT NULL,
        activity TEXT NOT NULL,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        notes TEXT NOT NULL,
        sortOrder INTEGER DEFAULT 0
      )
    ''');
  }

  /// Removes every itinerary row of a deleted trip.
  static Future<void> deleteForTrip(int tripId) async {
    final db = await _open();
    await db.delete('itinerary_items', where: 'tripId = ?', whereArgs: [tripId]);
  }

  Future<void>? _opening;

  Future<void> initialize() => _opening ??= _initialize();

  Future<void> _initialize() async {
    _database = await _open();
  }

  Future<void> loadItinerary(int tripId) async {
    if (_database == null) await initialize();
    
    final List<Map<String, dynamic>> maps = await _database!.query(
      'itinerary_items',
      where: 'tripId = ?',
      whereArgs: [tripId],
      orderBy: 'activity, date',
    );

    _items = maps.map((map) => ItineraryItem.fromMap(map)).toList()
      ..sort((a, b) {
        final byActivity = a.activity.compareTo(b.activity);
        if (byActivity != 0) return byActivity;
        return a.minutesOfDay.compareTo(b.minutesOfDay);
      });
    notifyListeners();
  }

  Future<void> addItineraryItem(ItineraryItem item) async {
    if (_database == null) await initialize();

    try {
      await _database!.insert(
        'itinerary_items',
        item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // Reload items to ensure we have the latest data
      await loadItinerary(item.tripId);
    } catch (e) {
      print('Error adding itinerary item: $e');
      rethrow;
    }
  }

  Future<void> updateItineraryItem(ItineraryItem item) async {
    if (_database == null) await initialize();

    try {
      await _database!.update(
        'itinerary_items',
        item.toMap(),
        where: 'id = ?',
        whereArgs: [item.id],
      );

      // Reload items to ensure we have the latest data
      await loadItinerary(item.tripId);
    } catch (e) {
      print('Error updating itinerary item: $e');
      rethrow;
    }
  }

  /// Renames an activity (all of its rows).
  Future<void> renameActivity(int tripId, String from, String to) async {
    if (_database == null) await initialize();
    await _database!.update(
      'itinerary_items',
      {'activity': to},
      where: 'tripId = ? AND activity = ?',
      whereArgs: [tripId, from],
    );
    await loadItinerary(tripId);
  }

  /// Deletes an activity together with all of its time slots.
  Future<void> deleteActivity(int tripId, String activity) async {
    if (_database == null) await initialize();
    await _database!.delete(
      'itinerary_items',
      where: 'tripId = ? AND activity = ?',
      whereArgs: [tripId, activity],
    );
    await loadItinerary(tripId);
  }

  Future<void> deleteItineraryItem(int id, int tripId) async {
    if (_database == null) await initialize();

    try {
      await _database!.delete(
        'itinerary_items',
        where: 'id = ?',
        whereArgs: [id],
      );

      // Reload items to ensure we have the latest data
      await loadItinerary(tripId);
    } catch (e) {
      print('Error deleting itinerary item: $e');
      rethrow;
    }
  }
}
