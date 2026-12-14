import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/activities/models/activity.dart';
import 'package:my_activity/features/activities/models/activity_enums.dart';

void main() {
  test('the activity date survives a save and load', () {
    final chosen = DateTime(2026, 1, 5, 9, 30);
    final activity = Activity(
      id: '1',
      title: 'Gym',
      description: '',
      category: 'Health',
      type: ActivityType.expense,
      status: ActivityStatus.active,
      priority: ActivityPriority.regular,
      timestamp: chosen,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

    final restored = Activity.fromMap(activity.toMap());
    expect(restored.timestamp, chosen);
  });
}
