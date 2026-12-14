import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/settings/providers/theme_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('theme choice is applied and remembered', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = ThemeProvider();
    await provider.setMode(ThemeMode.dark);
    expect(provider.mode, ThemeMode.dark);

    final reloaded = ThemeProvider();
    await Future<void>.delayed(Duration.zero);
    expect(reloaded.mode, ThemeMode.dark);
  });
}
