import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local, on-device accounts.
///
/// Each account is stored in SharedPreferences under `user_<email>` with a
/// random salt and a salted SHA-256 hash of the password. The signed-in user
/// (without password or salt) is kept under `user_data`, which is also what
/// [UserProvider] reads for the profile.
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
        if (decoded is Map && decoded['email'] is String) {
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

  static String _hash(String password, String? salt) {
    final input = salt == null ? password : '$salt:$password';
    return sha256.convert(utf8.encode(input)).toString();
  }

  static Map<String, dynamic> _publicUser(Map<String, dynamic> record) {
    return Map<String, dynamic>.from(record)
      ..remove('password')
      ..remove('salt');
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
      final salt = _newSalt();
      final record = <String, dynamic>{
        'email': normalized,
        'name': (name ?? '').trim(),
        'salt': salt,
        'password': _hash(password, salt),
        'createdAt': DateTime.now().toIso8601String(),
      };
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
      final salt = record['salt'] as String?;
      if (record['password'] != _hash(password, salt)) {
        throw const AuthException('Wrong password. Please try again.');
      }
      if (salt == null || key != accountKey(normalized)) {
        // Upgrade an old account: salted hash, lower-case email key.
        final newSalt = _newSalt();
        record['salt'] = newSalt;
        record['password'] = _hash(password, newSalt);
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
      if (record['password'] != _hash(currentPassword, record['salt'] as String?)) {
        throw const AuthException('Current password is wrong.');
      }
      final salt = _newSalt();
      record['salt'] = salt;
      record['password'] = _hash(newPassword, salt);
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
