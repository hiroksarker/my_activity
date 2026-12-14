import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
class LocationData {
  final double latitude;
  final double longitude;
  final double accuracy;
  final DateTime timestamp;
  final String? address;

  const LocationData({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.timestamp,
    this.address,
  });

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'accuracy': accuracy,
    'timestamp': timestamp.toIso8601String(),
    'address': address,
  };

  factory LocationData.fromJson(Map<String, dynamic> json) => LocationData(
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    accuracy: (json['accuracy'] as num).toDouble(),
    timestamp: DateTime.parse(json['timestamp']),
    address: json['address'],
  );
}

/// Where the last location came from.
enum LocationSource { gps, home }

/// Reads the device position. Returns null when location is off, permission
/// is denied, or no fix arrives in time. Swapped out in tests.
abstract class DeviceLocationSource {
  Future<LocationData?> currentPosition();
  Future<void> openLocationSettings();
  Future<void> openAppSettings();
}

class GeolocatorLocationSource implements DeviceLocationSource {
  const GeolocatorLocationSource();

  static LocationData _fromPosition(Position p) => LocationData(
        latitude: p.latitude,
        longitude: p.longitude,
        accuracy: p.accuracy,
        timestamp: p.timestamp,
        address: 'Current location',
      );

  @override
  Future<LocationData?> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever ||
        permission == LocationPermission.unableToDetermine) {
      return null;
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          // City-level accuracy is plenty for weather and saves battery.
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return _fromPosition(position);
    } on TimeoutException {
      final last = await Geolocator.getLastKnownPosition();
      return last == null ? null : _fromPosition(last);
    }
  }

  @override
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();

  @override
  Future<void> openAppSettings() => Geolocator.openAppSettings();
}

class LocationService {
  static LocationService? _instance;
  static LocationService get instance =>
      _instance ??= LocationService._(const GeolocatorLocationSource());

  /// Preference key for the "Use device location" switch in Settings.
  static const useDeviceLocationKey = 'use_device_location';

  LocationService._(this._device);

  @visibleForTesting
  LocationService.forTesting(DeviceLocationSource device) : _device = device;

  final DeviceLocationSource _device;
  LocationData? _lastKnownLocation;
  DateTime? _lastLocationUpdate;
  LocationSource _lastSource = LocationSource.home;

  // Cache location for 5 minutes
  static const Duration _locationCacheTimeout = Duration(minutes: 5);

  LocationData? get lastKnownLocation => _lastKnownLocation;

  /// Whether the last location came from GPS or from the home location.
  LocationSource get lastSource => _lastSource;

  /// Home location from `.env` (`HOME_LATITUDE`, `HOME_LONGITUDE`,
  /// `HOME_LOCATION_NAME`). Used when GPS is off or not allowed. Falls back
  /// to San Francisco when nothing valid is set.
  static LocationData configuredLocation() {
    String? read(String key) =>
        dotenv.isInitialized ? dotenv.maybeGet(key) : null;

    final lat = double.tryParse(read('HOME_LATITUDE') ?? '');
    final lon = double.tryParse(read('HOME_LONGITUDE') ?? '');
    final valid = lat != null &&
        lon != null &&
        lat >= -90 &&
        lat <= 90 &&
        lon >= -180 &&
        lon <= 180;

    return LocationData(
      latitude: valid ? lat : 37.7749,
      longitude: valid ? lon : -122.4194,
      accuracy: 5.0,
      timestamp: DateTime.now(),
      address: valid
          ? (read('HOME_LOCATION_NAME') ?? 'Home')
          : 'San Francisco, CA',
    );
  }

  /// The "Use device location" setting. On by default.
  static Future<bool> isDeviceLocationEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(useDeviceLocationKey) ?? true;
  }

  static Future<void> setDeviceLocationEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(useDeviceLocationKey, enabled);
    instance.clearCache();
  }

  /// Current location: GPS when allowed, otherwise the home location.
  /// Never returns null.
  Future<LocationData?> getCurrentLocation({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _lastKnownLocation != null &&
        _lastLocationUpdate != null &&
        DateTime.now().difference(_lastLocationUpdate!) <
            _locationCacheTimeout) {
      return _lastKnownLocation;
    }

    LocationData? location;
    var source = LocationSource.home;
    try {
      if (await isDeviceLocationEnabled()) {
        location = await _device.currentPosition();
        if (location != null) source = LocationSource.gps;
      }
    } catch (e) {
      if (kDebugMode) print('GPS unavailable, using home location: $e');
    }
    location ??= configuredLocation();

    _lastKnownLocation = location;
    _lastLocationUpdate = DateTime.now();
    _lastSource = source;
    return location;
  }

  /// Calculate distance between two points in kilometers
  double calculateDistance(
    double lat1, double lon1,
    double lat2, double lon2,
  ) {
    // Haversine formula implementation for distance calculation
    const double earthRadius = 6371; // Earth's radius in kilometers
    
    double dLat = _degreesToRadians(lat2 - lat1);
    double dLon = _degreesToRadians(lon2 - lon1);
    
    double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degreesToRadians(lat1)) * math.cos(_degreesToRadians(lat2)) *
        math.sin(dLon / 2) * math.sin(dLon / 2);
    
    double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    
    return earthRadius * c;
  }
  
  double _degreesToRadians(double degrees) {
    return degrees * (math.pi / 180);
  }

  /// Check if user is within a certain radius of a location (geofencing)
  Future<bool> isWithinRadius({
    required double targetLat,
    required double targetLon,
    required double radiusInKm,
  }) async {
    try {
      final currentLocation = await getCurrentLocation();
      if (currentLocation == null) return false;

      final distance = calculateDistance(
        currentLocation.latitude,
        currentLocation.longitude,
        targetLat,
        targetLon,
      );

      return distance <= radiusInKm;
    } catch (e) {
      if (kDebugMode) {
        print('Error checking radius: $e');
      }
      return false;
    }
  }

  /// A fresh location every [interval] (GPS or home location).
  Stream<LocationData> getLocationStream({
    Duration interval = const Duration(seconds: 30),
  }) async* {
    while (true) {
      await Future.delayed(interval);
      final location = await getCurrentLocation(forceRefresh: true);
      if (location != null) yield location;
    }
  }

  /// Opens the phone's location settings (to turn location on).
  Future<void> openLocationSettings() => _device.openLocationSettings();

  /// Opens this app's settings page (to allow location permission).
  Future<void> openAppSettings() => _device.openAppSettings();

  /// Format location for display
  String formatLocation(LocationData location) {
    return '${location.latitude.toStringAsFixed(6)}, ${location.longitude.toStringAsFixed(6)}';
  }

  /// Get location accuracy description
  String getAccuracyDescription(double accuracy) {
    if (accuracy <= 5) return 'Excellent';
    if (accuracy <= 10) return 'Good';
    if (accuracy <= 20) return 'Fair';
    return 'Poor';
  }

  /// Clear cached location data
  void clearCache() {
    _lastKnownLocation = null;
    _lastLocationUpdate = null;
  }
}