import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'location_service.dart';

/// Current conditions at the user's location.
class WeatherData {
  final double temperature;
  final double feelsLike;
  final int humidity;
  final String description;

  /// OpenWeatherMap style icon code (e.g. `01d`), kept for compatibility.
  final String icon;

  /// Wind speed in metres per second.
  final double windSpeed;

  /// Visibility in metres.
  final int visibility;
  final DateTime timestamp;
  final String location;

  /// WMO weather interpretation code, see https://open-meteo.com/en/docs.
  final int weatherCode;

  /// Chance of rain today in percent, when known.
  final int? precipitationProbability;

  const WeatherData({
    required this.temperature,
    required this.feelsLike,
    required this.humidity,
    required this.description,
    required this.icon,
    required this.windSpeed,
    required this.visibility,
    required this.timestamp,
    required this.location,
    this.weatherCode = 0,
    this.precipitationProbability,
  });

  Map<String, dynamic> toJson() => {
        'temperature': temperature,
        'feelsLike': feelsLike,
        'humidity': humidity,
        'description': description,
        'icon': icon,
        'windSpeed': windSpeed,
        'visibility': visibility,
        'timestamp': timestamp.toIso8601String(),
        'location': location,
        'weatherCode': weatherCode,
        'precipitationProbability': precipitationProbability,
      };

  factory WeatherData.fromJson(Map<String, dynamic> json) => WeatherData(
        temperature: (json['temperature'] as num).toDouble(),
        feelsLike: (json['feelsLike'] as num).toDouble(),
        humidity: (json['humidity'] as num).round(),
        description: json['description'] as String? ?? '',
        icon: json['icon'] as String? ?? '',
        windSpeed: (json['windSpeed'] as num).toDouble(),
        visibility: (json['visibility'] as num).round(),
        timestamp: DateTime.parse(json['timestamp'] as String),
        location: json['location'] as String? ?? '',
        weatherCode: (json['weatherCode'] as num?)?.round() ?? 0,
        precipitationProbability:
            (json['precipitationProbability'] as num?)?.round(),
      );

  bool get isRainy => WeatherCodes.isRain(weatherCode);
  bool get isSnowy => WeatherCodes.isSnow(weatherCode);
  bool get isStormy => WeatherCodes.isStorm(weatherCode);
  bool get isFoggy => WeatherCodes.isFog(weatherCode);

  String get temperatureDisplay => '${temperature.round()}°';
  String get feelsLikeDisplay => 'Feels like ${feelsLike.round()}°';
  String get humidityDisplay => '$humidity%';
  String get windSpeedDisplay => '${windSpeed.toStringAsFixed(1)} m/s';
  String get visibilityDisplay =>
      '${(visibility / 1000).toStringAsFixed(1)} km';
}

class WeatherForecast {
  final DateTime date;
  final double maxTemp;
  final double minTemp;
  final String description;
  final String icon;
  final int humidity;
  final double windSpeed;
  final int weatherCode;
  final int? precipitationProbability;

  const WeatherForecast({
    required this.date,
    required this.maxTemp,
    required this.minTemp,
    required this.description,
    required this.icon,
    required this.humidity,
    required this.windSpeed,
    this.weatherCode = 0,
    this.precipitationProbability,
  });

  String get maxTempDisplay => '${maxTemp.round()}°';
  String get minTempDisplay => '${minTemp.round()}°';
  String get tempRangeDisplay => '$minTempDisplay - $maxTempDisplay';
}

/// Helpers for WMO weather codes as returned by Open-Meteo.
class WeatherCodes {
  WeatherCodes._();

  static bool isRain(int c) =>
      (c >= 51 && c <= 67) || (c >= 80 && c <= 82) || isStorm(c);
  static bool isSnow(int c) => (c >= 71 && c <= 77) || c == 85 || c == 86;
  static bool isStorm(int c) => c >= 95;
  static bool isFog(int c) => c == 45 || c == 48;

  static String describe(int c) {
    if (c == 0) return 'Clear sky';
    if (c == 1) return 'Mainly clear';
    if (c == 2) return 'Partly cloudy';
    if (c == 3) return 'Overcast';
    if (isFog(c)) return 'Fog';
    if (c >= 51 && c <= 57) return 'Drizzle';
    if (c >= 61 && c <= 67) return 'Rain';
    if (c >= 71 && c <= 77) return 'Snow';
    if (c >= 80 && c <= 82) return 'Rain showers';
    if (c == 85 || c == 86) return 'Snow showers';
    if (c >= 95) return 'Thunderstorm';
    return 'Unknown';
  }

  /// Maps a WMO code to the closest OpenWeatherMap icon code.
  static String icon(int c, {bool isDay = true}) {
    final suffix = isDay ? 'd' : 'n';
    if (c == 0) return '01$suffix';
    if (c == 1) return '02$suffix';
    if (c == 2) return '03$suffix';
    if (c == 3) return '04$suffix';
    if (isFog(c)) return '50$suffix';
    if (c >= 51 && c <= 57) return '09$suffix';
    if (c >= 61 && c <= 67) return '10$suffix';
    if (c >= 80 && c <= 82) return '09$suffix';
    if (isSnow(c)) return '13$suffix';
    if (c >= 95) return '11$suffix';
    return '03$suffix';
  }
}

/// Weather for the Daily Explorer.
///
/// Uses the free Open-Meteo API (no API key needed). The previous
/// implementation called OpenWeatherMap's One Call 2.5 endpoint, which has
/// been shut down, and returned hard-coded mock weather whenever no key was
/// set, so the app always showed the same fake "22°, partly cloudy".
class WeatherService {
  static WeatherService? _instance;
  static WeatherService get instance => _instance ??= WeatherService._();

  WeatherService._({http.Client? client, LocationService? locationService})
      : _client = client ?? http.Client(),
        _locationService = locationService ?? LocationService.instance;

  /// For tests: a service with its own HTTP client and location source.
  @visibleForTesting
  factory WeatherService.withClient(
    http.Client client, {
    LocationService? locationService,
  }) =>
      WeatherService._(client: client, locationService: locationService);

  static const String _baseUrl = 'https://api.open-meteo.com/v1/forecast';
  static const Duration _requestTimeout = Duration(seconds: 10);
  static const Duration _weatherCacheTimeout = Duration(minutes: 10);

  final http.Client _client;
  final LocationService _locationService;

  WeatherData? _cachedWeather;
  DateTime? _lastWeatherUpdate;
  List<WeatherForecast>? _cachedForecast;
  DateTime? _lastForecastUpdate;
  String? _cacheKey;

  WeatherData? get cachedWeather => _cachedWeather;
  List<WeatherForecast>? get cachedForecast => _cachedForecast;

  bool _isFresh(DateTime? updated) =>
      updated != null &&
      DateTime.now().difference(updated) < _weatherCacheTimeout;

  /// Current weather for the user's location.
  Future<WeatherData?> getCurrentWeather({bool forceRefresh = false}) async {
    final location = await _locationService.getCurrentLocation();
    if (location == null) {
      if (kDebugMode) print('Cannot get weather: location not available');
      return _cachedWeather;
    }
    return getWeatherForLocation(
      location.latitude,
      location.longitude,
      locationName: location.address,
      forceRefresh: forceRefresh,
    );
  }

  /// Current weather (and today's forecast) for a specific location.
  Future<WeatherData?> getWeatherForLocation(
    double lat,
    double lon, {
    String? locationName,
    bool forceRefresh = false,
  }) async {
    final key = '${lat.toStringAsFixed(3)},${lon.toStringAsFixed(3)}';
    if (!forceRefresh &&
        key == _cacheKey &&
        _cachedWeather != null &&
        _isFresh(_lastWeatherUpdate)) {
      return _cachedWeather;
    }

    try {
      await _fetch(lat, lon, key, locationName);
      return _cachedWeather;
    } catch (e) {
      if (kDebugMode) print('Error getting weather for location: $e');
      // Only fall back to the cache if it is for the same place.
      return key == _cacheKey ? _cachedWeather : null;
    }
  }

  /// Daily forecast for the next 7 days.
  Future<List<WeatherForecast>?> getWeatherForecast({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedForecast != null &&
        _isFresh(_lastForecastUpdate)) {
      return _cachedForecast;
    }
    final location = await _locationService.getCurrentLocation();
    if (location == null) return _cachedForecast;

    try {
      final key =
          '${location.latitude.toStringAsFixed(3)},${location.longitude.toStringAsFixed(3)}';
      await _fetch(
          location.latitude, location.longitude, key, location.address);
      return _cachedForecast;
    } catch (e) {
      if (kDebugMode) print('Error getting weather forecast: $e');
      return _cachedForecast;
    }
  }

  Future<void> _fetch(
    double lat,
    double lon,
    String key,
    String? locationName,
  ) async {
    final uri = Uri.parse(_baseUrl).replace(queryParameters: {
      'latitude': lat.toString(),
      'longitude': lon.toString(),
      'current': 'temperature_2m,relative_humidity_2m,apparent_temperature,'
          'is_day,weather_code,wind_speed_10m,visibility',
      'daily': 'weather_code,temperature_2m_max,temperature_2m_min,'
          'precipitation_probability_max,wind_speed_10m_max,'
          'relative_humidity_2m_mean',
      'wind_speed_unit': 'ms',
      'timezone': 'auto',
      'forecast_days': '7',
    });

    final response = await _client.get(uri).timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw Exception('Weather request failed: ${response.statusCode}');
    }

    final data = json.decode(response.body) as Map<String, dynamic>;
    final parsed = parseResponse(
      data,
      locationName: locationName ?? 'Current Location',
    );

    _cachedWeather = parsed.current;
    _cachedForecast = parsed.forecast;
    _cacheKey = key;
    _lastWeatherUpdate = DateTime.now();
    _lastForecastUpdate = _lastWeatherUpdate;

    if (kDebugMode) {
      print('Weather updated for ${parsed.current.location}: '
          '${parsed.current.temperatureDisplay}');
    }
  }

  /// Parses an Open-Meteo `/v1/forecast` response.
  @visibleForTesting
  static ({WeatherData current, List<WeatherForecast> forecast}) parseResponse(
    Map<String, dynamic> data, {
    required String locationName,
  }) {
    double d(dynamic v, [double fallback = 0]) =>
        v is num ? v.toDouble() : fallback;
    int? i(dynamic v) => v is num ? v.round() : null;

    final current = data['current'] as Map<String, dynamic>? ?? const {};
    final daily = data['daily'] as Map<String, dynamic>? ?? const {};

    List<dynamic> col(String name) => daily[name] as List<dynamic>? ?? const [];
    final dates = col('time');
    final codes = col('weather_code');
    final maxT = col('temperature_2m_max');
    final minT = col('temperature_2m_min');
    final rain = col('precipitation_probability_max');
    final wind = col('wind_speed_10m_max');
    final hum = col('relative_humidity_2m_mean');

    dynamic at(List<dynamic> list, int index) =>
        index < list.length ? list[index] : null;

    final forecast = <WeatherForecast>[];
    for (var k = 0; k < dates.length; k++) {
      final code = i(at(codes, k)) ?? 0;
      forecast.add(WeatherForecast(
        date: DateTime.parse(dates[k] as String),
        maxTemp: d(at(maxT, k)),
        minTemp: d(at(minT, k)),
        description: WeatherCodes.describe(code),
        icon: WeatherCodes.icon(code),
        humidity: i(at(hum, k)) ?? 0,
        windSpeed: d(at(wind, k)),
        weatherCode: code,
        precipitationProbability: i(at(rain, k)),
      ));
    }

    final code = i(current['weather_code']) ?? 0;
    final isDay = (i(current['is_day']) ?? 1) == 1;
    final weather = WeatherData(
      temperature: d(current['temperature_2m']),
      feelsLike:
          d(current['apparent_temperature'], d(current['temperature_2m'])),
      humidity: i(current['relative_humidity_2m']) ?? 0,
      description: WeatherCodes.describe(code),
      icon: WeatherCodes.icon(code, isDay: isDay),
      windSpeed: d(current['wind_speed_10m']),
      // Open-Meteo leaves visibility out for some models; assume clear.
      visibility: i(current['visibility']) ?? 10000,
      timestamp: DateTime.now(),
      location: locationName,
      weatherCode: code,
      precipitationProbability:
          forecast.isNotEmpty ? forecast.first.precipitationProbability : null,
    );

    return (current: weather, forecast: forecast);
  }

  /// Whether the weather might affect travel plans.
  bool isWeatherAffectingTravel(WeatherData weather) {
    return weather.isRainy ||
        weather.isSnowy ||
        weather.isStormy ||
        weather.isFoggy ||
        weather.windSpeed > 10 ||
        weather.visibility < 1000;
  }

  /// Simple weather-based activity ideas.
  List<String> getActivityRecommendations(WeatherData weather) {
    final temp = weather.feelsLike;
    if (weather.isStormy) {
      return const [
        'Stay indoors until the storm passes',
        'Visit museums or galleries',
        'Catch up on plans and bookings',
      ];
    }
    if (weather.isRainy || (weather.precipitationProbability ?? 0) >= 60) {
      return const [
        'Visit museums or galleries',
        'Explore shopping centers',
        'Try indoor activities',
        'Visit cafes or restaurants',
      ];
    }
    if (weather.isSnowy || temp < 10) {
      return const [
        'Visit heated attractions',
        'Indoor entertainment',
        'Hot drinks at cafes',
        'Museums and galleries',
      ];
    }
    if (temp > 32) {
      return const [
        'Plan outdoor visits for early morning or evening',
        'Air-conditioned malls or museums',
        'Waterfront or pool time',
        'Stay hydrated and carry water',
      ];
    }
    if (temp > 25) {
      return const [
        'Visit parks or gardens',
        'Outdoor dining',
        'Walking tours',
        'Beach or waterfront activities',
      ];
    }
    return const [
      'City walking tours',
      'Outdoor sightseeing',
      'Park visits',
      'Outdoor markets',
    ];
  }

  String getWeatherIconUrl(String iconCode) =>
      'https://openweathermap.org/img/wn/$iconCode@2x.png';

  void clearCache() {
    _cachedWeather = null;
    _lastWeatherUpdate = null;
    _cachedForecast = null;
    _lastForecastUpdate = null;
    _cacheKey = null;
  }
}
