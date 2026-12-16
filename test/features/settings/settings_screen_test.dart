import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/core/storage/secure_store.dart';
import 'package:my_activity/features/auth/providers/auth_provider.dart';
import 'package:my_activity/features/daily_explorer/services/location_service.dart';
import 'package:my_activity/features/settings/providers/theme_provider.dart';
import 'package:my_activity/features/settings/screens/settings_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('settings has no "coming soon" items and a GPS switch',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    SecureStore.instance = MemorySecureStore();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
      ],
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('coming soon'), findsNothing);
    expect(find.text('Change password'), findsOneWidget);
    expect(find.text('Use device location'), findsOneWidget);

    // The switch reads the saved setting (on by default).
    final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(tile.value, isTrue);
    expect(await LocationService.isDeviceLocationEnabled(), isTrue);

    await tester.scrollUntilVisible(find.text('Send Feedback'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send Feedback'));
    await tester.pumpAndSettle();
    expect(find.text('Send feedback'), findsOneWidget);
    final link = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(link.data, contains('github.com/hiroksarker/my_activity/issues'));
  });
}
