import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/core/theme/app_theme.dart';

void main() {
  test('dark theme keeps dark cards, dialogs and fields', () {
    final theme = AppTheme.darkTheme;
    final surface = theme.colorScheme.surface;
    expect(theme.brightness, Brightness.dark);
    expect(theme.cardTheme.color, surface);
    expect(theme.dialogTheme.backgroundColor, surface);
    expect(theme.bottomSheetTheme.backgroundColor, surface);
    expect(theme.inputDecorationTheme.fillColor, isNot(Colors.white));
    // Text must stand out from the cards it sits on.
    expect(theme.colorScheme.onSurface.computeLuminance(),
        greaterThan(surface.computeLuminance() + 0.5));
  });

  test('light theme is unchanged: white cards', () {
    expect(AppTheme.lightTheme.cardTheme.color, const Color(0xFFFFFFFF));
  });
}
