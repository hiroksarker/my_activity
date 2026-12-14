import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/activities/models/activity.dart';
import 'package:my_activity/features/activities/models/activity_enums.dart';
import 'package:my_activity/features/home/services/productivity_insights.dart';

Activity _activity(
  String id, {
  ActivityStatus status = ActivityStatus.active,
  ActivityPriority priority = ActivityPriority.regular,
  String category = 'Work',
  required DateTime created,
  DateTime? updated,
}) =>
    Activity(
      id: id,
      title: 'Task $id',
      description: '',
      category: category,
      type: ActivityType.expense,
      status: status,
      priority: priority,
      timestamp: created,
      createdAt: created,
      updatedAt: updated ?? created,
    );

void main() {
  final now = DateTime(2026, 12, 14, 10); // a Monday

  test('empty list gives a get-started insight and zero rate', () {
    final r = ProductivityInsights.analyze([], now: now);
    expect(r.total, 0);
    expect(r.completionRate, 0);
    expect(r.insights.first.title, 'Get started');
    expect(r.lastDays, hasLength(14));
  });

  test('completion rate ignores archived activities', () {
    final r = ProductivityInsights.analyze([
      _activity('1', status: ActivityStatus.completed, created: now),
      _activity('2', status: ActivityStatus.active, created: now),
      _activity('3', status: ActivityStatus.archived, created: now),
    ], now: now);
    expect(r.completionRate, 50);
    expect(r.archived, 1);
  });

  test('streak counts consecutive completion days up to today', () {
    final r = ProductivityInsights.analyze([
      for (var d = 0; d < 3; d++)
        _activity('c$d',
            status: ActivityStatus.completed,
            created: now.subtract(Duration(days: d)),
            updated: now.subtract(Duration(days: d))),
      _activity('old',
          status: ActivityStatus.completed,
          created: now.subtract(const Duration(days: 5)),
          updated: now.subtract(const Duration(days: 5))),
    ], now: now);
    expect(r.streakDays, 3);
    expect(r.insights.any((i) => i.title == '3-day streak'), isTrue);
  });

  test('week over week trend compares the last 7 days with the 7 before', () {
    final r = ProductivityInsights.analyze([
      for (var i = 0; i < 4; i++)
        _activity('this$i',
            status: ActivityStatus.completed,
            created: now,
            updated: now.subtract(Duration(days: i))),
      _activity('last',
          status: ActivityStatus.completed,
          created: now,
          updated: now.subtract(const Duration(days: 9))),
    ], now: now);
    expect(r.completedThisWeek, 4);
    expect(r.completedLastWeek, 1);
    expect(r.insights.any((i) => i.title == 'Trending up'), isTrue);
  });

  test('flags open high-priority and stale activities first', () {
    final r = ProductivityInsights.analyze([
      _activity('u',
          priority: ActivityPriority.urgent,
          created: now.subtract(const Duration(days: 1))),
      _activity('s', created: now.subtract(const Duration(days: 30))),
      _activity('d', status: ActivityStatus.completed, created: now),
    ], now: now);
    expect(r.insights.first.title, '1 high-priority item open');
    expect(r.insights.first.message, contains('Task u'));
    expect(r.insights.any((i) => i.title == 'Gathering dust'), isTrue);
  });

  test('chart series has created and completed per day', () {
    final r = ProductivityInsights.analyze([
      _activity('a', created: now),
      _activity('b',
          status: ActivityStatus.completed,
          created: now.subtract(const Duration(days: 1)),
          updated: now),
    ], now: now);
    expect(r.lastDays.last.day, DateTime(2026, 12, 14));
    expect(r.lastDays.last.created, 1);
    expect(r.lastDays.last.completed, 1);
    expect(r.lastDays[r.lastDays.length - 2].created, 1);
  });
}
