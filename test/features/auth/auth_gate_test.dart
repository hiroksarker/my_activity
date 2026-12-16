import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/core/storage/secure_store.dart';
import 'package:my_activity/features/auth/pages/auth_gate.dart';
import 'package:my_activity/features/auth/providers/auth_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    AuthProvider.pbkdf2Iterations = 1000;
    AuthProvider.hasher = (p, s, i) async => AuthProvider.pbkdf2(p, s, i);
  });

  testWidgets('login screen first, home after login, login after sign out',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    SecureStore.instance = MemorySecureStore();
    final auth = AuthProvider();
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: auth,
      child: const MaterialApp(
        home: AuthGate(child: Scaffold(body: Text('HOME'))),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    // Sign up from the sign-up page.
    await tester.tap(find.byKey(const Key('go_to_signup')));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Hirok');
    await tester.enterText(fields.at(1), 'me@example.com');
    await tester.enterText(fields.at(2), 'Secret#123');
    await tester.enterText(fields.at(3), 'Secret#123');
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Sign Up'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign Up'));
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);

    await tester.runAsync(auth.signOut);
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    // Wrong password shows an error and stays on the login screen.
    await tester.enterText(
        find.byKey(const Key('login_email')), 'me@example.com');
    await tester.enterText(find.byKey(const Key('login_password')), 'wrong');
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_error')), findsOneWidget);

    await tester.enterText(
        find.byKey(const Key('login_password')), 'Secret#123');
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });
}
