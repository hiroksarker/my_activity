import '../../activities/models/activity.dart';
import '../../activities/models/activity_enums.dart';

/// How an insight should be presented.
enum InsightTone { positive, neutral, warning }

class ProductivityInsight {
  final String title;
  final String message;
  final InsightTone tone;

  /// Higher shows first.
  final int weight;

  const ProductivityInsight({
    required this.title,
    required this.message,
    required this.tone,
    required this.weight,
  });
}

/// Created and completed counts for one day.
class DailyActivityCount {
  final DateTime day;
  final int created;
  final int completed;

  const DailyActivityCount(this.day, this.created, this.completed);
}

/// Summary numbers plus ranked insights for the Analytics screen.
class ProductivityReport {
  final int total;
  final int active;
  final int completed;
  final int archived;
  final double completionRate;
  final int completedThisWeek;
  final int completedLastWeek;
  final int streakDays;
  final List<DailyActivityCount> lastDays;
  final List<ProductivityInsight> insights;

  const ProductivityReport({
    required this.total,
    required this.active,
    required this.completed,
    required this.archived,
    required this.completionRate,
    required this.completedThisWeek,
    required this.completedLastWeek,
    required this.streakDays,
    required this.lastDays,
    required this.insights,
  });
}

/// Rule-based productivity insights computed on the device from the user's
/// own activities. Nothing leaves the phone.
///
/// Completion time is approximated by `updatedAt` of completed activities,
/// because the schema does not store a separate completion date.
class ProductivityInsights {
  ProductivityInsights._();

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static ProductivityReport analyze(
    List<Activity> activities, {
    DateTime? now,
    int chartDays = 14,
  }) {
    final today = _day(now ?? DateTime.now());
    final total = activities.length;
    final completedList =
        activities.where((a) => a.status == ActivityStatus.completed).toList();
    final activeList =
        activities.where((a) => a.status == ActivityStatus.active).toList();
    final archived =
        activities.where((a) => a.status == ActivityStatus.archived).length;

    // Archived items were set aside on purpose, so leave them out of the rate.
    final considered = completedList.length + activeList.length;
    final completionRate =
        considered == 0 ? 0.0 : completedList.length / considered * 100;

    // Completions per day.
    final completedByDay = <DateTime, int>{};
    for (final a in completedList) {
      final d = _day(a.updatedAt);
      completedByDay[d] = (completedByDay[d] ?? 0) + 1;
    }
    final createdByDay = <DateTime, int>{};
    for (final a in activities) {
      final d = _day(a.createdAt);
      createdByDay[d] = (createdByDay[d] ?? 0) + 1;
    }

    int completedBetween(DateTime from, DateTime to) => completedByDay.entries
        .where((e) => !e.key.isBefore(from) && e.key.isBefore(to))
        .fold(0, (sum, e) => sum + e.value);

    final tomorrow = today.add(const Duration(days: 1));
    final weekStart = today.subtract(const Duration(days: 6));
    final lastWeekStart = weekStart.subtract(const Duration(days: 7));
    final thisWeek = completedBetween(weekStart, tomorrow);
    final lastWeek = completedBetween(lastWeekStart, weekStart);

    // Streak: consecutive days with a completion, ending today (or
    // yesterday, so the streak isn't "lost" first thing in the morning).
    var streak = 0;
    var cursor = completedByDay.containsKey(today)
        ? today
        : today.subtract(const Duration(days: 1));
    while (completedByDay.containsKey(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final lastDays = List.generate(chartDays, (i) {
      final d = today.subtract(Duration(days: chartDays - 1 - i));
      return DailyActivityCount(
          d, createdByDay[d] ?? 0, completedByDay[d] ?? 0);
    });

    final insights = <ProductivityInsight>[];

    if (total == 0) {
      insights.add(const ProductivityInsight(
        title: 'Get started',
        message: 'Add your first activity and insights will appear here.',
        tone: InsightTone.neutral,
        weight: 100,
      ));
    }

    // Completion rate.
    if (considered >= 3) {
      final rate = completionRate.round();
      if (completionRate >= 70) {
        insights.add(ProductivityInsight(
          title: 'Strong follow-through',
          message: 'You finish $rate% of what you start. Keep it up!',
          tone: InsightTone.positive,
          weight: 40,
        ));
      } else if (completionRate < 40) {
        insights.add(ProductivityInsight(
          title: 'Too much open at once',
          message: 'Only $rate% of your activities are done. Try picking '
              'the top 3 for today and finishing those first.',
          tone: InsightTone.warning,
          weight: 60,
        ));
      }
    }

    // Week over week.
    if (thisWeek > 0 || lastWeek > 0) {
      if (lastWeek == 0) {
        insights.add(ProductivityInsight(
          title: 'Back in motion',
          message: 'You completed $thisWeek '
              '${thisWeek == 1 ? 'activity' : 'activities'} in the last 7 days.',
          tone: InsightTone.positive,
          weight: 45,
        ));
      } else {
        final change = ((thisWeek - lastWeek) / lastWeek * 100).round();
        if (change >= 10) {
          insights.add(ProductivityInsight(
            title: 'Trending up',
            message: 'You completed $change% more this week than last week '
                '($thisWeek vs $lastWeek).',
            tone: InsightTone.positive,
            weight: 50,
          ));
        } else if (change <= -10) {
          insights.add(ProductivityInsight(
            title: 'Slower week',
            message: 'You completed ${change.abs()}% less than last week '
                '($thisWeek vs $lastWeek). A small win today gets you going again.',
            tone: InsightTone.warning,
            weight: 55,
          ));
        } else {
          insights.add(ProductivityInsight(
            title: 'Steady pace',
            message: 'About the same as last week ($thisWeek vs $lastWeek).',
            tone: InsightTone.neutral,
            weight: 20,
          ));
        }
      }
    }

    // Streak.
    if (streak >= 2) {
      insights.add(ProductivityInsight(
        title: '$streak-day streak',
        message: 'You have completed something $streak days in a row.',
        tone: InsightTone.positive,
        weight: 48,
      ));
    }

    // Urgent work still open.
    final urgent = activeList
        .where((a) =>
            a.priority == ActivityPriority.urgent ||
            a.priority == ActivityPriority.high ||
            a.priority == ActivityPriority.important)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (urgent.isNotEmpty) {
      final n = urgent.length;
      insights.add(ProductivityInsight(
        title: '$n high-priority ${n == 1 ? 'item' : 'items'} open',
        message: 'Start with "${urgent.first.title}", the oldest one.',
        tone: InsightTone.warning,
        weight: 80,
      ));
    }

    // Stale items.
    final staleCutoff = today.subtract(const Duration(days: 14));
    final stale =
        activeList.where((a) => a.updatedAt.isBefore(staleCutoff)).length;
    if (stale > 0) {
      insights.add(ProductivityInsight(
        title: 'Gathering dust',
        message: '$stale ${stale == 1 ? 'activity has' : 'activities have'} '
            'not changed in over 2 weeks. Finish or archive '
            '${stale == 1 ? 'it' : 'them'} to clear your list.',
        tone: InsightTone.warning,
        weight: 58,
      ));
    }

    // Best weekday.
    if (completedList.length >= 5) {
      final byWeekday = List.filled(7, 0);
      for (final a in completedList) {
        byWeekday[a.updatedAt.weekday - 1]++;
      }
      var best = 0;
      for (var i = 1; i < 7; i++) {
        if (byWeekday[i] > byWeekday[best]) best = i;
      }
      final share = (byWeekday[best] / completedList.length * 100).round();
      if (share >= 25) {
        insights.add(ProductivityInsight(
          title: '${_weekdays[best]}s are your best day',
          message: '$share% of your completed activities happen on '
              '${_weekdays[best]}s. Schedule hard tasks then.',
          tone: InsightTone.neutral,
          weight: 30,
        ));
      }
    }

    // Category focus.
    if (activeList.length >= 3) {
      final byCategory = <String, int>{};
      for (final a in activeList) {
        final c = a.category.trim().isEmpty ? 'Uncategorized' : a.category;
        byCategory[c] = (byCategory[c] ?? 0) + 1;
      }
      final top =
          byCategory.entries.reduce((a, b) => a.value >= b.value ? a : b);
      final share = (top.value / activeList.length * 100).round();
      if (share >= 50) {
        insights.add(ProductivityInsight(
          title: 'Focus: ${top.key}',
          message: '$share% of your open activities are in ${top.key}.',
          tone: InsightTone.neutral,
          weight: 25,
        ));
      }
    }

    if (total > 0 && activeList.isEmpty) {
      insights.add(const ProductivityInsight(
        title: 'All clear',
        message: 'Nothing open right now. A good time to plan what is next.',
        tone: InsightTone.positive,
        weight: 35,
      ));
    }

    insights.sort((a, b) => b.weight.compareTo(a.weight));

    return ProductivityReport(
      total: total,
      active: activeList.length,
      completed: completedList.length,
      archived: archived,
      completionRate: completionRate,
      completedThisWeek: thisWeek,
      completedLastWeek: lastWeek,
      streakDays: streak,
      lastDays: lastDays,
      insights: insights,
    );
  }
}
