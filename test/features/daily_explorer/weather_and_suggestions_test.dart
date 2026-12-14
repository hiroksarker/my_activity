import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:my_activity/features/daily_explorer/models/pb_dates.dart';
import 'package:my_activity/features/daily_explorer/models/travel_activity.dart';
import 'package:my_activity/features/daily_explorer/models/travel_alert.dart';
import 'package:my_activity/features/daily_explorer/services/smart_suggestions.dart';
import 'package:my_activity/features/daily_explorer/services/weather_service.dart';

final _sample = {
  'current': {
    'temperature_2m': 29.4,
    'relative_humidity_2m': 78,
    'apparent_temperature': 34.1,
    'is_day': 1,
    'weather_code': 63,
    'wind_speed_10m': 4.2,
    'visibility': 8000,
  },
  'daily': {
    'time': ['2026-12-14', '2026-12-15'],
    'weather_code': [63, 0],
    'temperature_2m_max': [31.0, 30.0],
    'temperature_2m_min': [24.0, 23.5],
    'precipitation_probability_max': [85, 10],
    'wind_speed_10m_max': [6.1, 3.0],
    'relative_humidity_2m_mean': [80, 65],
  },
};

WeatherData _weather({int code = 0, double feels = 22, int? rain}) =>
    WeatherData(
      temperature: feels,
      feelsLike: feels,
      humidity: 50,
      description: WeatherCodes.describe(code),
      icon: WeatherCodes.icon(code),
      windSpeed: 3,
      visibility: 10000,
      timestamp: DateTime(2026, 12, 14),
      location: 'Test',
      weatherCode: code,
      precipitationProbability: rain,
    );

TravelActivity _trip(
  String title,
  DateTime start,
  DateTime end, {
  ActivityType type = ActivityType.attraction,
  ActivityStatus status = ActivityStatus.upcoming,
}) =>
    TravelActivity(
      id: title,
      title: title,
      description: '',
      startTime: start,
      endTime: end,
      type: type,
      status: status,
      location: '',
      details: const {},
      attachments: const [],
      notes: const [],
      userId: 'u',
      createdAt: start,
      updatedAt: start,
    );

void main() {
  group('Open-Meteo parsing', () {
    test('parses current weather and the daily forecast', () {
      final parsed =
          WeatherService.parseResponse(_sample, locationName: 'Dhaka');
      expect(parsed.current.temperature, 29.4);
      expect(parsed.current.feelsLike, 34.1);
      expect(parsed.current.humidity, 78);
      expect(parsed.current.description, 'Rain');
      expect(parsed.current.isRainy, isTrue);
      expect(parsed.current.precipitationProbability, 85);
      expect(parsed.current.location, 'Dhaka');
      expect(parsed.forecast, hasLength(2));
      expect(parsed.forecast[1].description, 'Clear sky');
      expect(parsed.forecast[1].icon, '01d');
    });

    test('fetches through the HTTP client and caches the result', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        expect(request.url.host, 'api.open-meteo.com');
        expect(request.url.queryParameters['latitude'], '23.8');
        return http.Response(jsonEncode(_sample), 200);
      });
      final service = WeatherService.withClient(client);

      final first = await service.getWeatherForLocation(23.8, 90.4);
      final second = await service.getWeatherForLocation(23.8, 90.4);
      expect(first?.description, 'Rain');
      expect(identical(first, second), isTrue);
      expect(calls, 1);
    });

    test('returns null instead of fake weather when the request fails',
        () async {
      final service = WeatherService.withClient(
          MockClient((_) async => http.Response('oops', 500)));
      expect(await service.getWeatherForLocation(1, 2), isNull);
    });
  });

  group('PocketBase dates', () {
    test('empty dates do not throw', () {
      final alert = TravelAlert.fromJson({
        'id': 'a',
        'priority': 'high',
        'timestamp': '2026-12-14 10:00:00.000Z',
        'expiresAt': '',
      });
      expect(alert.expiresAt, isNull);
      expect(alert.timestamp.isUtc, isFalse);
    });

    test('dates are written in PocketBase format, in UTC', () {
      final utc = DateTime.utc(2026, 12, 14, 18, 5);
      expect(toPbDate(utc), '2026-12-14 18:05:00.000Z');
      expect(parsePbDate(toPbDate(utc)), utc.toLocal());
    });

    test('activity round trip keeps the times', () {
      final start = DateTime(2026, 12, 14, 9);
      final trip = _trip('Museum', start, start.add(const Duration(hours: 2)));
      final back = TravelActivity.fromJson(trip.toJson());
      expect(back.startTime, start);
      expect(back.endTime, start.add(const Duration(hours: 2)));
    });
  });

  group('Smart suggestions', () {
    final now = DateTime(2026, 12, 14, 10);

    test('activity status follows the clock', () {
      final t = _trip('Walk', now.subtract(const Duration(minutes: 30)),
          now.add(const Duration(minutes: 30)));
      expect(t.effectiveStatusAt(now), ActivityStatus.active);
      expect(t.effectiveStatusAt(now.add(const Duration(hours: 1))),
          ActivityStatus.completed);
      final cancelled = _trip('X', now, now, status: ActivityStatus.cancelled);
      expect(cancelled.effectiveStatusAt(now), ActivityStatus.cancelled);
    });

    test('warns about rain for upcoming outdoor plans', () {
      final s = SmartSuggestionEngine.build(
        activities: [
          _trip('City tour', now.add(const Duration(hours: 3)),
              now.add(const Duration(hours: 5))),
        ],
        weather: _weather(code: 61, rain: 90),
        now: now,
      );
      expect(s.any((x) => x.title == 'Rain expected'), isTrue);
    });

    test('reminds about a flight within three hours first', () {
      final s = SmartSuggestionEngine.build(
        activities: [
          _trip('Flight to Sylhet', now.add(const Duration(hours: 2)),
              now.add(const Duration(hours: 3)),
              type: ActivityType.flight),
        ],
        now: now,
      );
      expect(s.first.title, 'Head to the airport');
      expect(s.first.priority, SuggestionPriority.high);
    });

    test('spots schedule clashes and free time', () {
      final s = SmartSuggestionEngine.build(
        activities: [
          _trip('A', now.add(const Duration(hours: 1)),
              now.add(const Duration(hours: 2))),
          _trip('B', now.add(const Duration(minutes: 90)),
              now.add(const Duration(hours: 3))),
          _trip('C', now.add(const Duration(hours: 6)),
              now.add(const Duration(hours: 7))),
        ],
        now: now,
      );
      expect(s.any((x) => x.kind == SuggestionKind.conflict), isTrue);
      expect(s.any((x) => x.kind == SuggestionKind.freeTime), isTrue);
    });

    test('suggests ideas for an empty day', () {
      final s = SmartSuggestionEngine.build(
        activities: const [],
        weather: _weather(code: 0, feels: 22),
        now: now,
      );
      expect(s.single.title, 'Ideas for today');
    });

    test('heat advice on very hot days', () {
      final s = SmartSuggestionEngine.build(
        activities: const [],
        weather: _weather(code: 0, feels: 36),
        now: now,
      );
      expect(s.any((x) => x.title == 'Hot day'), isTrue);
    });
  });
}
