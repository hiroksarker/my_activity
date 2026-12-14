import 'package:flutter/foundation.dart';
import '../models/travel_activity.dart';
import '../models/travel_alert.dart';
import '../models/travel_memory.dart';
import '../services/pocketbase_service.dart';
import '../services/location_service.dart';
import '../services/weather_service.dart';
import '../services/smart_suggestions.dart';

class DailyExplorerProvider extends ChangeNotifier {
  final PocketBaseService _pocketbaseService = PocketBaseService();
  final LocationService _locationService = LocationService.instance;
  final WeatherService _weatherService = WeatherService.instance;

  // State
  List<TravelActivity> _todayActivities = [];
  List<TravelAlert> _activeAlerts = [];
  List<TravelMemory> _todayMemories = [];
  TravelActivity? _currentActivity;
  LocationData? _currentLocation;
  WeatherData? _currentWeather;
  bool _isLoading = false;
  String? _error;

  // Getters
  List<TravelActivity> get todayActivities => _todayActivities;
  List<TravelAlert> get activeAlerts => _activeAlerts;
  List<TravelMemory> get todayMemories => _todayMemories;
  TravelActivity? get currentActivity => _currentActivity;
  LocationData? get currentLocation => _currentLocation;
  WeatherData? get currentWeather => _currentWeather;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// Context-aware tips from today's plan, the time and the weather.
  List<SmartSuggestion> get suggestions => SmartSuggestionEngine.build(
        activities: _todayActivities,
        weather: _currentWeather,
      );

  /// Reloads everything shown on the dashboard.
  Future<void> refreshAll({bool forceRefresh = false}) async {
    await Future.wait([
      loadTodayActivities(),
      loadActiveAlerts(),
      updateLocation(forceRefresh: forceRefresh),
    ]);
    // Weather depends on the location, so fetch it after.
    await updateWeather(forceRefresh: forceRefresh);
  }

  /// Hides an alert right away and marks it dismissed on the server. If the
  /// server call fails the alert comes back.
  Future<void> dismissAlert(TravelAlert alert) async {
    final index = _activeAlerts.indexWhere((a) => a.id == alert.id);
    if (index == -1) return;
    _activeAlerts = List.of(_activeAlerts)..removeAt(index);
    notifyListeners();
    try {
      await _pocketbaseService.dismissAlert(alert.id);
    } catch (e) {
      if (kDebugMode) print('Error dismissing alert: $e');
      _activeAlerts = List.of(_activeAlerts)
        ..insert(index.clamp(0, _activeAlerts.length), alert);
      notifyListeners();
      rethrow;
    }
  }

  // Load today's activities
  Future<void> loadTodayActivities() async {
    try {
      _setLoading(true);
      
      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));

      final activities = await _pocketbaseService.getActivities(
        startDate: startOfDay,
        endDate: endOfDay,
      );

      _todayActivities = activities;
      _updateCurrentActivity();
      _clearError();
    } catch (e) {
      _setError('Failed to load activities: $e');
    } finally {
      _setLoading(false);
    }
  }

  // Load active alerts
  Future<void> loadActiveAlerts() async {
    try {
      final alerts = await _pocketbaseService.getAlerts(activeOnly: true);
      _activeAlerts = alerts;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) print('Error loading alerts: $e');
    }
  }

  /// True when the current location came from GPS, false when it is the
  /// home location from `.env` (GPS off, permission denied or no fix).
  bool get isUsingGps => _locationService.lastSource == LocationSource.gps;

  /// Gets a fresh GPS fix (or the home location) and the weather for it.
  Future<void> refreshLocationAndWeather() async {
    await updateLocation(forceRefresh: true);
    await updateWeather(forceRefresh: true);
  }

  Future<void> openLocationPermissionSettings() =>
      _locationService.openAppSettings();

  // Update current location
  Future<void> updateLocation({bool forceRefresh = false}) async {
    try {
      final location = await _locationService.getCurrentLocation(
        forceRefresh: forceRefresh,
      );
      
      if (location != null) {
        _currentLocation = location;
        notifyListeners();
      }
    } catch (e) {
      if (kDebugMode) print('Error updating location: $e');
    }
  }

  // Update weather information
  Future<void> updateWeather({bool forceRefresh = false}) async {
    try {
      final weather = await _weatherService.getCurrentWeather(
        forceRefresh: forceRefresh,
      );
      
      if (weather != null) {
        _currentWeather = weather;
        notifyListeners();
      }
    } catch (e) {
      if (kDebugMode) print('Error updating weather: $e');
    }
  }

  void _updateCurrentActivity() {
    final now = DateTime.now();
    // Use the clock, not only the stored status: an "upcoming" activity whose
    // start time has passed is the one happening now.
    final running = _todayActivities
        .where((a) => a.effectiveStatusAt(now) == ActivityStatus.active);
    _currentActivity = running.isEmpty ? null : running.first;
    notifyListeners();
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void _setError(String error) {
    _error = error;
    notifyListeners();
  }

  void _clearError() {
    _error = null;
    notifyListeners();
  }
}