import '../models/travel_activity.dart';
import 'weather_service.dart';

enum SuggestionKind { weather, timing, conflict, freeTime, wellbeing, idea }

enum SuggestionPriority { low, medium, high }

class SmartSuggestion {
  final SuggestionKind kind;
  final SuggestionPriority priority;
  final String title;
  final String message;

  const SmartSuggestion({
    required this.kind,
    required this.priority,
    required this.title,
    required this.message,
  });
}

/// Context-aware tips for the Daily Explorer, built on the device from
/// today's plan, the clock and the weather.
class SmartSuggestionEngine {
  SmartSuggestionEngine._();

  static const _outdoorTypes = {
    ActivityType.attraction,
    ActivityType.transport,
  };

  static String _time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  static String _duration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h == 0) return '$m min';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  static List<SmartSuggestion> build({
    required List<TravelActivity> activities,
    WeatherData? weather,
    DateTime? now,
    int limit = 5,
  }) {
    final clock = now ?? DateTime.now();
    final out = <SmartSuggestion>[];

    final plan = activities
        .where((a) => a.status != ActivityStatus.cancelled)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final upcoming = plan.where((a) => a.startTime.isAfter(clock)).toList();

    // 1. Time to leave.
    for (final a in upcoming) {
      final until = a.startTime.difference(clock);
      if (a.type == ActivityType.flight && until <= const Duration(hours: 3)) {
        out.add(SmartSuggestion(
          kind: SuggestionKind.timing,
          priority: SuggestionPriority.high,
          title: 'Head to the airport',
          message: '"${a.title}" departs at ${_time(a.startTime)} '
              '(in ${_duration(until)}). Check-in usually closes 45 to 60 '
              'minutes before departure.',
        ));
        break;
      }
      if (until <= const Duration(minutes: 60)) {
        out.add(SmartSuggestion(
          kind: SuggestionKind.timing,
          priority: SuggestionPriority.high,
          title: 'Starting soon',
          message:
              '"${a.title}"${a.location.isNotEmpty ? ' at ${a.location}' : ''} '
              'starts in ${_duration(until)}.',
        ));
        break;
      }
    }

    // 2. Overlapping plans.
    for (var i = 0; i + 1 < plan.length; i++) {
      final a = plan[i];
      final b = plan[i + 1];
      if (b.startTime.isBefore(a.endTime) && a.endTime.isAfter(clock)) {
        out.add(SmartSuggestion(
          kind: SuggestionKind.conflict,
          priority: SuggestionPriority.high,
          title: 'Schedule clash',
          message: '"${a.title}" runs until ${_time(a.endTime)} but '
              '"${b.title}" starts at ${_time(b.startTime)}.',
        ));
        break;
      }
    }

    // 3. Delays.
    final delayed = plan.where((a) => a.status == ActivityStatus.delayed);
    if (delayed.isNotEmpty) {
      out.add(SmartSuggestion(
        kind: SuggestionKind.timing,
        priority: SuggestionPriority.high,
        title: 'Delay on your plan',
        message: '"${delayed.first.title}" is delayed. Check whether later '
            'plans need to move.',
      ));
    }

    // 4. Weather against outdoor plans.
    if (weather != null) {
      final outdoor = upcoming.where((a) => _outdoorTypes.contains(a.type));
      final wet = weather.isRainy ||
          weather.isStormy ||
          (weather.precipitationProbability ?? 0) >= 60;
      if (wet && outdoor.isNotEmpty) {
        final first = outdoor.first;
        out.add(SmartSuggestion(
          kind: SuggestionKind.weather,
          priority: weather.isStormy
              ? SuggestionPriority.high
              : SuggestionPriority.medium,
          title: weather.isStormy ? 'Storm warning' : 'Rain expected',
          message: '"${first.title}" at ${_time(first.startTime)} is outdoors. '
              '${weather.isStormy ? 'Consider moving it indoors or later.' : 'Take an umbrella or have an indoor backup.'}',
        ));
      } else if (weather.isFoggy || weather.visibility < 1000) {
        out.add(const SmartSuggestion(
          kind: SuggestionKind.weather,
          priority: SuggestionPriority.medium,
          title: 'Low visibility',
          message: 'Fog can slow down roads and flights. Leave extra time.',
        ));
      } else if (weather.windSpeed > 10) {
        out.add(SmartSuggestion(
          kind: SuggestionKind.weather,
          priority: SuggestionPriority.medium,
          title: 'Strong wind',
          message: 'Wind is ${weather.windSpeedDisplay}. Ferries and '
              'small flights may be affected.',
        ));
      }

      if (weather.feelsLike >= 32) {
        out.add(SmartSuggestion(
          kind: SuggestionKind.wellbeing,
          priority: SuggestionPriority.medium,
          title: 'Hot day',
          message: 'It feels like ${weather.feelsLike.round()}°. Drink water '
              'and keep outdoor plans to the morning or evening.',
        ));
      } else if (weather.feelsLike <= 5) {
        out.add(SmartSuggestion(
          kind: SuggestionKind.wellbeing,
          priority: SuggestionPriority.low,
          title: 'Cold out',
          message: 'It feels like ${weather.feelsLike.round()}°. Dress warmly.',
        ));
      }
    }

    // 5. Free time between plans.
    final remaining = plan.where((a) => a.endTime.isAfter(clock)).toList();
    for (var i = 0; i + 1 < remaining.length; i++) {
      final gapStart =
          remaining[i].endTime.isAfter(clock) ? remaining[i].endTime : clock;
      final gap = remaining[i + 1].startTime.difference(gapStart);
      if (gap >= const Duration(hours: 2)) {
        final idea = weather != null
            ? WeatherService.instance
                .getActivityRecommendations(weather)
                .first
                .toLowerCase()
            : 'explore nearby';
        out.add(SmartSuggestion(
          kind: SuggestionKind.freeTime,
          priority: SuggestionPriority.low,
          title: '${_duration(gap)} free',
          message: 'Between "${remaining[i].title}" and '
              '"${remaining[i + 1].title}". Good time to $idea.',
        ));
        break;
      }
    }

    // 6. Meals.
    final hasMealSoon = plan.any((a) =>
        a.type == ActivityType.restaurant &&
        a.endTime.isAfter(clock) &&
        a.startTime.difference(clock) <= const Duration(hours: 2));
    final mealTime = (clock.hour >= 12 && clock.hour < 14) ||
        (clock.hour >= 19 && clock.hour < 21);
    if (mealTime && !hasMealSoon && plan.isNotEmpty) {
      out.add(SmartSuggestion(
        kind: SuggestionKind.wellbeing,
        priority: SuggestionPriority.low,
        title: clock.hour < 17 ? 'Lunch break?' : 'Dinner time?',
        message: 'No meal is planned for the next couple of hours.',
      ));
    }

    // 7. Empty day ideas.
    if (upcoming.isEmpty && weather != null) {
      final ideas = WeatherService.instance.getActivityRecommendations(weather);
      out.add(SmartSuggestion(
        kind: SuggestionKind.idea,
        priority: SuggestionPriority.low,
        title: plan.isEmpty ? 'Ideas for today' : 'Ideas for the rest of today',
        message: '${weather.description}, ${weather.temperatureDisplay}. '
            'Try: ${ideas.take(3).join(', ').toLowerCase()}.',
      ));
    }

    out.sort((a, b) => b.priority.index.compareTo(a.priority.index));
    return out.take(limit).toList();
  }
}
