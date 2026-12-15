import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/auth/providers/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AuthProvider> _ready([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  final auth = AuthProvider();
  while (!auth.isReady) {
    await Future<void>.delayed(Duration.zero);
  }
  return auth;
}

String _hex2b64(String hex) => base64Url.encode([
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16)
    ]);

void main() {
  // Keep the suite fast; the real value is checked below.
  setUp(() => AuthProvider.pbkdf2Iterations = 1000);

  test('PBKDF2-HMAC-SHA256 matches published test vectors', () {
    expect(AuthProvider.pbkdf2('password', 'salt', 1),
        _hex2b64('120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b'));
    expect(AuthProvider.pbkdf2('password', 'salt', 2),
        _hex2b64('ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43'));
    expect(AuthProvider.pbkdf2('password', 'salt', 4096),
        _hex2b64('c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a'));
  });

  test('a session for an account that does not exist is ignored', () async {
    final auth = await _ready({
      'user_data': json.encode({'email': 'ghost@example.com', 'name': 'G'}),
    });
    expect(auth.isAuthenticated, isFalse);
  });

  test('old salted one-round SHA-256 accounts are upgraded to PBKDF2',
      () async {
    const salt = 'abc';
    final oldHash =
        sha256.convert(utf8.encode('$salt:Secret#123')).toString();
    final auth = await _ready({
      'user_a@b.co':
          json.encode({'email': 'a@b.co', 'salt': salt, 'password': oldHash}),
    });
    await auth.signIn(email: 'a@b.co', password: 'Secret#123');
    expect(auth.isAuthenticated, isTrue);

    final prefs = await SharedPreferences.getInstance();
    final record = json.decode(prefs.getString('user_a@b.co')!) as Map;
    expect(record['kdf'], AuthProvider.kdfName);
    expect(record['iterations'], AuthProvider.pbkdf2Iterations);
    expect(record['password'], isNot(oldHash));
    expect(auth.user!.containsKey('kdf'), isFalse);
  });

  test('raising the round count re-hashes on the next sign-in', () async {
    final auth = await _ready();
    await auth.signUp(email: 'a@b.co', password: 'Secret#123');
    await auth.signOut();
    AuthProvider.pbkdf2Iterations = 2000;
    await auth.signIn(email: 'a@b.co', password: 'Secret#123');
    final prefs = await SharedPreferences.getInstance();
    final record = json.decode(prefs.getString('user_a@b.co')!) as Map;
    expect(record['iterations'], 2000);
  });

  test('starts signed out on a fresh install', () async {
    final auth = await _ready();
    expect(auth.isAuthenticated, isFalse);
  });

  test('a name-only profile from older builds is not a session', () async {
    final auth = await _ready({'user_data': json.encode({'name': 'Hirok'})});
    expect(auth.isAuthenticated, isFalse);
  });

  test('sign up signs in, hides the password and salts the hash', () async {
    final auth = await _ready();
    await auth.signUp(email: ' Me@Example.com ', password: 'Secret#123', name: 'Me');

    expect(auth.isAuthenticated, isTrue);
    expect(auth.user!['email'], 'me@example.com');
    expect(auth.user!.containsKey('password'), isFalse);

    final prefs = await SharedPreferences.getInstance();
    final record = json.decode(prefs.getString('user_me@example.com')!) as Map;
    expect(record['salt'], isNotEmpty);
    expect(record['password'],
        isNot(sha256.convert(utf8.encode('Secret#123')).toString()));
  });

  test('duplicate email is refused', () async {
    final auth = await _ready();
    await auth.signUp(email: 'a@b.co', password: 'Secret#123');
    await auth.signOut();
    expect(() => auth.signUp(email: 'A@B.co', password: 'x'),
        throwsA(isA<AuthException>()));
  });

  test('sign out, wrong password, then right password', () async {
    final auth = await _ready();
    await auth.signUp(email: 'a@b.co', password: 'Secret#123');
    await auth.signOut();
    expect(auth.isAuthenticated, isFalse);

    await expectLater(auth.signIn(email: 'a@b.co', password: 'nope'),
        throwsA(isA<AuthException>()));
    expect(auth.isAuthenticated, isFalse);

    await auth.signIn(email: 'A@B.CO', password: 'Secret#123');
    expect(auth.isAuthenticated, isTrue);
  });

  test('session survives a restart', () async {
    final auth = await _ready();
    await auth.signUp(email: 'a@b.co', password: 'Secret#123', name: 'A');
    final restarted = AuthProvider();
    while (!restarted.isReady) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(restarted.user!['name'], 'A');
  });

  test('old unsalted accounts still log in and get upgraded', () async {
    final legacyHash = sha256.convert(utf8.encode('Secret#123')).toString();
    final auth = await _ready({
      'user_Old@Mail.com':
          json.encode({'email': 'Old@Mail.com', 'password': legacyHash}),
    });
    await auth.signIn(email: 'Old@Mail.com', password: 'Secret#123');
    expect(auth.isAuthenticated, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('user_Old@Mail.com'), isNull);
    final record = json.decode(prefs.getString('user_old@mail.com')!) as Map;
    expect(record['salt'], isNotNull);

    await auth.signOut();
    await auth.signIn(email: 'old@mail.com', password: 'Secret#123');
    expect(auth.isAuthenticated, isTrue);
  });

  test('change password needs the current one', () async {
    final auth = await _ready();
    await auth.signUp(email: 'a@b.co', password: 'Secret#123');
    await expectLater(
        auth.changePassword(currentPassword: 'bad', newPassword: 'New#12345'),
        throwsA(isA<AuthException>()));
    await auth.changePassword(
        currentPassword: 'Secret#123', newPassword: 'New#12345');
    await auth.signOut();
    await auth.signIn(email: 'a@b.co', password: 'New#12345');
    expect(auth.isAuthenticated, isTrue);
  });

  test('updateName changes the session and the account', () async {
    final auth = await _ready();
    await auth.signUp(email: 'a@b.co', password: 'Secret#123', name: 'Old');
    await auth.updateName('New');
    await auth.signOut();
    await auth.signIn(email: 'a@b.co', password: 'Secret#123');
    expect(auth.user!['name'], 'New');
  });
}
