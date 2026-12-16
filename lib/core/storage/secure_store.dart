import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Small key-value store for secrets: the database key, accounts and the
/// login session.
///
/// The app uses [SecureStore.instance], which is backed by the platform
/// keystore (Android Keystore via EncryptedSharedPreferences, iOS / macOS
/// Keychain, libsecret on Linux). Unlike SharedPreferences, other apps and
/// copied backups cannot read or change these values.
abstract class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// Every stored key with its value.
  Future<Map<String, String>> readAll();

  static SecureStore instance = KeychainSecureStore();
}

/// [SecureStore] backed by flutter_secure_storage.
class KeychainSecureStore implements SecureStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    // Readable after the first unlock, so the app can start in the
    // background; never copied to another device.
    iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device),
    mOptions: MacOsOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<Map<String, String>> readAll() => _storage.readAll();
}

/// In-memory [SecureStore] for tests.
@visibleForTesting
class MemorySecureStore implements SecureStore {
  MemorySecureStore([Map<String, String>? values]) : values = {...?values};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<Map<String, String>> readAll() async => Map.of(values);
}
