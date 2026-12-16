import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/secure_store.dart';

/// Local, on-device accounts.
///
/// Accounts, the login session and the failed-login counter live in
/// [SecureStore] (Keystore / Keychain), not in SharedPreferences: a plain
/// preferences file can be read and edited, which let anyone who could
/// write it sign in as an existing user without the password.
///
/// Each account is stored under `account_<email>` with a random salt and a
/// PBKDF2-HMAC-SHA256 hash of the password ([pbkdf2Iterations] rounds).
/// Accounts from older builds (in SharedPreferences, unsalted or one-round
/// SHA-256) are moved into secure storage on start-up and re-hashed the next
/// time they sign in. Their old preferences session is dropped, so people
/// sign in once after the update.
///
/// After [maxFreeAttempts] wrong passwords in a row, sign-in is locked for
/// 30 seconds, doubling with each further failure up to 15 minutes.
class AuthProvider extends ChangeNotifier {
  static const sessionKey = 'session';
  static const guardKey = 'login_guard';
  static String accountKey(String email) => 'account_${normalizeEmail(email)}';
  static String normalizeEmail(String email) => email.trim().toLowerCase();

  /// Where older builds kept accounts and the session.
  static const _legacySessionKey = 'user_data';
  static const _legacyAccountPrefix = 'user_';

  /// One message for "no such account" and "wrong password", so the login
  /// screen does not reveal which emails have an account.
  static const wrongCredentials = 'Email or password is wrong.';

  static const maxFreeAttempts = 5;
  static const _firstLock = Duration(seconds: 30);
  static const _maxLock = Duration(minutes: 15);

  /// Clock, replaced in tests.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  final _logger = Logger();
  final SecureStore _store;
  final Future<SharedPreferences> _prefs;
  Map<String, dynamic>? _user;
  bool _isReady = false;
  bool _isLoading = false;
  String? _error;

  AuthProvider({SecureStore? store, Future<SharedPreferences>? prefs})
      : _store = store ?? SecureStore.instance,
        _prefs = prefs ?? SharedPreferences.getInstance() {
    _init();
  }

  Future<void> _init() async {
    try {
      await _migrateFromPreferences();
      final session = await _store.read(sessionKey);
      if (session != null) {
        final decoded = json.decode(session);
        // The account must still exist: a session for a deleted account is
        // not a sign-in.
        if (decoded is Map &&
            decoded['email'] is String &&
            await _store.read(accountKey(decoded['email'] as String)) != null) {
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

  /// Moves accounts saved in SharedPreferences by older builds into secure
  /// storage and deletes them (and the old session) from preferences.
  Future<void> _migrateFromPreferences() async {
    final prefs = await _prefs;
    for (final key in prefs.getKeys().toList()) {
      if (!key.startsWith(_legacyAccountPrefix) || key == _legacySessionKey) {
        continue;
      }
      final email = key.substring(_legacyAccountPrefix.length);
      if (!email.contains('@')) continue;
      final raw = prefs.getString(key);
      if (raw != null) {
        try {
          final record = Map<String, dynamic>.from(json.decode(raw) as Map);
          record['email'] = normalizeEmail(email);
          final target = accountKey(email);
          if (await _store.read(target) == null) {
            await _store.write(target, json.encode(record));
          }
        } catch (e) {
          _logger.w('Skipped an unreadable old account', error: e);
          continue; // leave it in place rather than lose it
        }
      }
      await prefs.remove(key);
    }
    // Never trust the old, editable session; sign in again instead.
    await prefs.remove(_legacySessionKey);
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
        (List<Object> a) => pbkdf2(a[0] as String, a[1] as String, a[2] as int),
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

  // --- failed-login guard ----------------------------------------------------

  Future<Map<String, dynamic>> _readGuard() async {
    final raw = await _store.read(guardKey);
    if (raw == null) return {};
    try {
      return Map<String, dynamic>.from(json.decode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  /// Throws while sign-in is locked after too many wrong passwords.
  Future<void> _checkNotLocked() async {
    final until = DateTime.tryParse('${(await _readGuard())['lockedUntil']}');
    if (until == null) return;
    final left = until.difference(now());
    if (left > Duration.zero) {
      final seconds = left.inSeconds + 1;
      throw AuthException(seconds > 90
          ? 'Too many wrong attempts. Try again in ${(seconds / 60).ceil()} minutes.'
          : 'Too many wrong attempts. Try again in $seconds seconds.');
    }
  }

  Future<void> _recordFailure() async {
    final guard = await _readGuard();
    final failures = ((guard['failures'] as int?) ?? 0) + 1;
    guard['failures'] = failures;
    if (failures >= maxFreeAttempts) {
      final steps = min(failures - maxFreeAttempts, 10);
      var lock = _firstLock * (1 << steps);
      if (lock > _maxLock) lock = _maxLock;
      guard['lockedUntil'] = now().add(lock).toIso8601String();
    }
    await _store.write(guardKey, json.encode(guard));
  }

  Future<void> _clearFailures() => _store.delete(guardKey);

  // --- accounts -------------------------------------------------------------

  Future<Map<String, dynamic>?> _readAccount(String email) async {
    final raw = await _store.read(accountKey(email));
    return raw == null
        ? null
        : Map<String, dynamic>.from(json.decode(raw) as Map);
  }

  Future<void> _writeAccount(Map<String, dynamic> record) =>
      _store.write(accountKey(record['email'] as String), json.encode(record));

  /// Creates an account and signs it in.
  Future<void> signUp({
    required String email,
    required String password,
    String? name,
  }) {
    return _run(() async {
      final normalized = normalizeEmail(email);
      if (await _readAccount(normalized) != null) {
        throw const AuthException(
            'This email is already registered. Try logging in instead.');
      }
      final record = <String, dynamic>{
        'email': normalized,
        'name': (name ?? '').trim(),
        'createdAt': DateTime.now().toIso8601String(),
      };
      await _setPassword(record, password);
      await _writeAccount(record);
      await _startSession(record);
      _logger.i('Account created');
    });
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) {
    return _run(() async {
      await _checkNotLocked();
      final record = await _readAccount(email);
      if (record == null) {
        // Spend the same time as a real check, so timing does not tell
        // whether the email has an account.
        await _slowHash(password, _newSalt(), pbkdf2Iterations);
        await _recordFailure();
        throw const AuthException(wrongCredentials);
      }
      if (!await _verify(record, password)) {
        await _recordFailure();
        throw const AuthException(wrongCredentials);
      }
      await _clearFailures();
      if (_needsRehash(record)) {
        // Upgrade an old account to the current PBKDF2 settings.
        await _setPassword(record, password);
        await _writeAccount(record);
      }
      await _startSession(record);
      _logger.i('Signed in');
    });
  }

  Future<void> _startSession(Map<String, dynamic> record) async {
    final public = _publicUser(record);
    await _store.write(sessionKey, json.encode(public));
    _user = public;
  }

  Future<void> signOut() {
    return _run(() async {
      await _store.delete(sessionKey);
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
      await _checkNotLocked();
      final record = await _readAccount(email);
      if (record == null) throw const AuthException('Account not found.');
      if (!await _verify(record, currentPassword)) {
        await _recordFailure();
        throw const AuthException('Current password is wrong.');
      }
      await _clearFailures();
      await _setPassword(record, newPassword);
      await _writeAccount(record);
    });
  }

  /// Keeps the account's name in step with the profile screen.
  Future<void> updateName(String name) async {
    final email = _user?['email'] as String?;
    if (email == null) return;
    final record = await _readAccount(email);
    if (record != null) {
      record['name'] = name;
      await _writeAccount(record);
    }
    _user = {...?_user, 'name': name};
    await _store.write(sessionKey, json.encode(_user));
    notifyListeners();
  }
}

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}
