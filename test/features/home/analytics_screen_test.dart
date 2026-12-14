import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/core/initialization/app_initializer.dart';
import 'package:my_activity/features/activities/models/activity_enums.dart';
import 'package:my_activity/features/activities/providers/activity_provider.dart';
import 'package:my_activity/features/home/screens/analytics_screen.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('shows the activity chart and insights', (tester) async {
    late ActivityProvider provider;
    await tester.runAsync(() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppInitializer.databaseVersion,
          onCreate: (db, _) => AppInitializer.createTables(db),
        ),
      );
      provider = ActivityProvider(db);
      await provider.initialized;
      await provider.addActivity(
        title: 'Finish report',
        description: '',
        category: 'Work',
        type: ActivityType.expense,
        status: ActivityStatus.active,
        priority: ActivityPriority.urgent,
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: AnalyticsScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(BarChart), findsOneWidget);
    expect(find.text('Productivity Insights'), findsOneWidget);
    await tester.scrollUntilVisible(
        find.text('1 high-priority item open'), 200);
    expect(find.text('1 high-priority item open'), findsOneWidget);
  });
}
