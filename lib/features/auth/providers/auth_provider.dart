import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local, on-device accounts.
///
/// Each account is stored in SharedPreferences under `user_<email>` with a
/// random salt and a PBKDF2-HMAC-SHA256 hash of the password. A single
/// SHA-256 is fast enough that a copied preferences file could be brute
/// forced in minutes, so the hash is stretched with [pbkdf2Iterations]
/// rounds. Accounts from older builds (unsalted or one-round SHA-256) are
/// upgraded the next time they sign in. The signed-in user (without password
/// or salt) is kept under `user_data`, which is also what [UserProvider]
/// reads for the profile.
class AuthProvider extends ChangeNotifier {
  static const sessionKey = 'user_data';
  static String accountKey(String email) => 'user_${normalizeEmail(email)}';
  static String normalizeEmail(String email) => email.trim().toLowerCase();

  final _logger = Logger();
  final Future<SharedPreferences> _prefs;
  Map<String, dynamic>? _user;
  bool _isReady = false;
  bool _isLoading = false;
  String? _error;

  AuthProvider({Future<SharedPreferences>? prefs})
      : _prefs = prefs ?? SharedPreferences.getInstance() {
    _init();
  }

  Future<void> _init() async {
    try {
      final prefs = await _prefs;
      final userData = prefs.getString(sessionKey);
      if (userData != null) {
        final decoded = json.decode(userData);
        // Older builds saved a profile without an account (just a name).
        // Only a record with an email is a signed-in session.
        // The account must still exist: a session for a deleted (or
        // hand-written) account is not a sign-in.
        if (decoded is Map &&
            decoded['email'] is String &&
            prefs.getString(accountKey(decoded['email'] as String)) != null) {
          _user = _publicUser(Map<String, dynamic>.from(decoded));
        }
      }
    } catch (e) {
      _logger.e('Could not restore session', error: e);
    } finally {
      _isReady = true;
      notifyListeners();
    }
  }

  /// The signed-in user: `email`, `name`, `createdAt`. Never the password.
  Map<String, dynamic>? get user => _user;

  /// False until the saved session has been read at start-up.
  bool get isReady => _isReady;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _user != null;

  static String _newSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64Url.encode(bytes);
  }

  /// Current password hashing scheme, stored with each account.
  static const kdfName = 'pbkdf2-sha256';

  /// PBKDF2 rounds for new hashes. Lowered only in tests.
  @visibleForTesting
  static int pbkdf2Iterations = 100000;

  /// One round of SHA-256, used by older builds. Only for checking old
  /// accounts, never for new hashes.
  static String _legacyHash(String password, String? salt) {
    final input = salt == null ? password : '$salt:$password';
    return sha256.convert(utf8.encode(input)).toString();
  }

  /// PBKDF2-HMAC-SHA256 (RFC 8018) with a 32-byte output.
  @visibleForTesting
  static String pbkdf2(String password, String salt, int iterations) {
    final hmac = Hmac(sha256, utf8.encode(password));
    var u = hmac.convert([...utf8.encode(salt), 0, 0, 0, 1]).bytes;
    final out = List<int>.from(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return base64Url.encode(out);
  }

  static Future<String> _isolateHash(
      String password, String salt, int iterations) {
    // Off the UI thread, so the login button does not freeze.
    return compute(
        (List<Object> a) =>
            pbkdf2(a[0] as String, a[1] as String, a[2] as int),
        [password, salt, iterations]);
  }

  /// Runs [pbkdf2]. Widget tests swap in a same-isolate version, because a
  /// background isolate never finishes inside `testWidgets`' fake clock.
  @visibleForTesting
  static Future<String> Function(String password, String salt, int iterations)
      hasher = _isolateHash;

  static Future<String> _slowHash(
          String password, String salt, int iterations) =>
      hasher(password, salt, iterations);

  /// Fills [record] with a fresh salt and hash for [password].
  static Future<void> _setPassword(
      Map<String, dynamic> record, String password) async {
    final salt = _newSalt();
    final iterations = pbkdf2Iterations;
    record['salt'] = salt;
    record['kdf'] = kdfName;
    record['iterations'] = iterations;
    record['password'] = await _slowHash(password, salt, iterations);
  }

  /// Checks [password] against a stored record, whatever scheme made it.
  static Future<bool> _verify(
      Map<String, dynamic> record, String password) async {
    final stored = record['password'];
    if (stored is! String) return false;
    final salt = record['salt'] as String?;
    final String actual;
    if (record['kdf'] == kdfName && salt != null) {
      final iterations = record['iterations'];
      if (iterations is! int || iterations < 1) return false;
      actual = await _slowHash(password, salt, iterations);
    } else {
      actual = _legacyHash(password, salt);
    }
    return _constantTimeEquals(actual, stored);
  }

  /// Whether a record should be re-hashed with the current settings.
  static bool _needsRehash(Map<String, dynamic> record) =>
      record['kdf'] != kdfName ||
      record['salt'] == null ||
      (record['iterations'] as int? ?? 0) < pbkdf2Iterations;

  static bool _constantTimeEquals(String a, String b) {
    final x = utf8.encode(a);
    final y = utf8.encode(b);
    var diff = x.length ^ y.length;
    for (var i = 0; i < x.length && i < y.length; i++) {
      diff |= x[i] ^ y[i];
    }
    return diff == 0;
  }

  static Map<String, dynamic> _publicUser(Map<String, dynamic> record) {
    return Map<String, dynamic>.from(record)
      ..remove('password')
      ..remove('salt')
      ..remove('kdf')
      ..remove('iterations');
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      return await action();
    } catch (e) {
      _error = e is AuthException ? e.message : e.toString();
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Creates an account and signs it in.
  Future<void> signUp({
    required String email,
    required String password,
    String? name,
  }) {
    return _run(() async {
      final prefs = await _prefs;
      final normalized = normalizeEmail(email);
      if (prefs.getString(accountKey(normalized)) != null) {
        throw const AuthException(
            'This email is already registered. Try logging in instead.');
      }
      final record = <String, dynamic>{
        'email': normalized,
        'name': (name ?? '').trim(),
        'createdAt': DateTime.now().toIso8601String(),
      };
      await _setPassword(record, password);
      await prefs.setString(accountKey(normalized), json.encode(record));
      await _startSession(prefs, record);
      _logger.i('Account created');
    });
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) {
    return _run(() async {
      final prefs = await _prefs;
      final normalized = normalizeEmail(email);
      // Accounts made by older builds used the email exactly as typed.
      final key = prefs.getString(accountKey(normalized)) != null
          ? accountKey(normalized)
          : 'user_${email.trim()}';
      final stored = prefs.getString(key);
      if (stored == null) {
        throw const AuthException('No account found for this email.');
      }
      final record = Map<String, dynamic>.from(json.decode(stored) as Map);
      if (!await _verify(record, password)) {
        throw const AuthException('Wrong password. Please try again.');
      }
      if (_needsRehash(record) || key != accountKey(normalized)) {
        // Upgrade an old account: PBKDF2 hash, lower-case email key.
        await _setPassword(record, password);
        record['email'] = normalized;
        await prefs.setString(accountKey(normalized), json.encode(record));
        if (key != accountKey(normalized)) await prefs.remove(key);
      }
      await _startSession(prefs, record);
      _logger.i('Signed in');
    });
  }

  Future<void> _startSession(
      SharedPreferences prefs, Map<String, dynamic> record) async {
    final public = _publicUser(record);
    await prefs.setString(sessionKey, json.encode(public));
    _user = public;
  }

  Future<void> signOut() {
    return _run(() async {
      final prefs = await _prefs;
      await prefs.remove(sessionKey);
      _user = null;
      _logger.i('Signed out');
    });
  }

  /// Changes the password of the signed-in user.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    return _run(() async {
      final email = _user?['email'] as String?;
      if (email == null) throw const AuthException('You are not signed in.');
      final prefs = await _prefs;
      final stored = prefs.getString(accountKey(email));
      if (stored == null) throw const AuthException('Account not found.');
      final record = Map<String, dynamic>.from(json.decode(stored) as Map);
      if (!await _verify(record, currentPassword)) {
        throw const AuthException('Current password is wrong.');
      }
      await _setPassword(record, newPassword);
      await prefs.setString(accountKey(email), json.encode(record));
    });
  }

  /// Keeps the account's name in step with the profile screen.
  Future<void> updateName(String name) async {
    final email = _user?['email'] as String?;
    if (email == null) return;
    final prefs = await _prefs;
    final stored = prefs.getString(accountKey(email));
    if (stored != null) {
      final record = Map<String, dynamic>.from(json.decode(stored) as Map);
      record['name'] = name;
      await prefs.setString(accountKey(email), json.encode(record));
    }
    _user = {...?_user, 'name': name};
    await prefs.setString(sessionKey, json.encode(_user));
    notifyListeners();
  }
}

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}
