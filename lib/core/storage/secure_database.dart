import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;
import 'package:sqflite_sqlcipher/sqflite.dart'
    show
        Database,
        DatabaseException,
        DatabaseFactory,
        OnDatabaseConfigureFn,
        OnDatabaseCreateFn,
        OnDatabaseVersionChangeFn,
        OpenDatabaseOptions,
        Sqflite,
        inMemoryDatabasePath;
import 'package:sqlite3/open.dart';

import 'secure_store.dart';

/// Opens the app's SQLite databases encrypted with SQLCipher (AES-256).
///
/// * Android, iOS, macOS: `sqflite_sqlcipher`.
/// * Linux, Windows: `sqflite_common_ffi` with the system SQLCipher library
///   (`libsqlcipher` / `sqlcipher.dll`). Without it the desktop build still
///   works, but its databases stay unencrypted and a warning is logged.
///
/// The key is 32 random bytes made on first start and kept in [SecureStore]
/// (Keystore / Keychain), never in the app's files. A database written by an
/// older, unencrypted build is converted in place the first time it opens.
class SecureDatabase {
  SecureDatabase._();

  /// Name of the database key in [SecureStore].
  static const keyName = 'sqlcipher_key_v1';

  /// Tests set this to open plain databases through `sqflite_common_ffi`.
  @visibleForTesting
  static DatabaseFactory? testFactory;

  static final _log = Logger();
  static Future<String>? _key;
  static DatabaseFactory? _desktopFactory;
  static bool _warnedNoCipher = false;

  static bool get _isDesktop =>
      !kIsWeb && (Platform.isLinux || Platform.isWindows);

  static DatabaseFactory get _desktop => _desktopFactory ??=
      ffi.createDatabaseFactoryFfi(ffiInit: _loadSqlCipherLibrary);

  /// Folder that holds the databases.
  static Future<String> databasesPath() {
    final test = testFactory;
    if (test != null) return test.getDatabasesPath();
    return _isDesktop ? _desktop.getDatabasesPath() : cipher.getDatabasesPath();
  }

  /// Opens (or creates) [fileName] in [databasesPath], encrypted.
  static Future<Database> open(
    String fileName, {
    int? version,
    OnDatabaseConfigureFn? onConfigure,
    OnDatabaseCreateFn? onCreate,
    OnDatabaseVersionChangeFn? onUpgrade,
  }) async {
    final test = testFactory;
    if (test != null) {
      final path = fileName == inMemoryDatabasePath
          ? fileName
          : p.join(await test.getDatabasesPath(), fileName);
      return test.openDatabase(path,
          options: OpenDatabaseOptions(
              version: version,
              onConfigure: onConfigure,
              onCreate: onCreate,
              onUpgrade: onUpgrade));
    }

    final path = p.join(await databasesPath(), fileName);
    final key = await _databaseKey();
    await _restoreInterruptedSwap(path);
    await _encryptIfPlain(path, key);

    Future<Database> openKeyed() => _openKeyed(path, key,
        version: version,
        onConfigure: onConfigure,
        onCreate: onCreate,
        onUpgrade: onUpgrade);
    try {
      return await openKeyed();
    } on DatabaseException catch (e) {
      if (!e.toString().contains('not a database')) rethrow;
      // The file cannot be read with this key (for example the keystore was
      // reset). Nothing can recover it, so keep the file for support and
      // start empty instead of failing on every launch.
      final aside = '$path.unreadable-${DateTime.now().millisecondsSinceEpoch}';
      _log.e('Database $fileName cannot be decrypted; moved to $aside');
      await File(path).rename(aside);
      await _deleteSidecars(path);
      return openKeyed();
    }
  }

  // --- key ------------------------------------------------------------------

  static Future<String> _databaseKey() {
    return _key ??= _loadOrCreateKey().catchError((Object e) {
      _key = null; // try again next time instead of caching the failure
      throw e;
    });
  }

  static Future<String> _loadOrCreateKey() async {
    final store = SecureStore.instance;
    final existing = await store.read(keyName);
    if (existing != null && _isHexKey(existing)) return existing;
    final random = Random.secure();
    final key = List.generate(
            32, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    await store.write(keyName, key);
    return key;
  }

  /// The key goes into SQL text (PRAGMA cannot take parameters), so only
  /// accept the 64 hex characters this class makes.
  static bool _isHexKey(String key) => RegExp(r'^[0-9a-f]{64}$').hasMatch(key);

  // --- opening --------------------------------------------------------------

  static Future<Database> _openKeyed(
    String path,
    String key, {
    int? version,
    OnDatabaseConfigureFn? onConfigure,
    OnDatabaseCreateFn? onCreate,
    OnDatabaseVersionChangeFn? onUpgrade,
  }) {
    assert(_isHexKey(key));
    if (_isDesktop) {
      return _desktop.openDatabase(path,
          options: OpenDatabaseOptions(
            version: version,
            onConfigure: (db) async {
              // Must be the first statement on the connection.
              await db.execute("PRAGMA key = '$key'");
              if (!await _hasCipher(db)) _warnNoCipher();
              await onConfigure?.call(db);
            },
            onCreate: onCreate,
            onUpgrade: onUpgrade,
          ));
    }
    return cipher.openDatabase(path,
        password: key,
        version: version,
        onConfigure: onConfigure,
        onCreate: onCreate,
        onUpgrade: onUpgrade);
  }

  static Future<Database> _openPlain(String path) => _isDesktop
      ? _desktop.openDatabase(path,
          options: OpenDatabaseOptions(singleInstance: false))
      : cipher.openDatabase(path, singleInstance: false);

  static Future<bool> _hasCipher(Database db) async {
    final rows = await db.rawQuery('PRAGMA cipher_version');
    return rows.isNotEmpty && rows.first.values.first != null;
  }

  static void _warnNoCipher() {
    if (_warnedNoCipher) return;
    _warnedNoCipher = true;
    _log.w('SQLCipher library not found: desktop databases '
        'are NOT encrypted. Install libsqlcipher (Linux) or sqlcipher.dll '
        '(Windows).');
  }

  // --- converting an unencrypted database -----------------------------------

  static const _sqliteHeader = 'SQLite format 3\u0000';

  static Future<bool> _isPlainSqlite(File file) async {
    final raf = await file.open();
    try {
      final head = await raf.read(_sqliteHeader.length);
      return String.fromCharCodes(head) == _sqliteHeader;
    } finally {
      await raf.close();
    }
  }

  static String _backupPath(String path) => '$path.plain-backup';
  static String _tempPath(String path) => '$path.encrypting';

  /// If the app stopped half-way through [_encryptIfPlain], put the original
  /// file back so the conversion simply runs again.
  static Future<void> _restoreInterruptedSwap(String path) async {
    final backup = File(_backupPath(path));
    if (await backup.exists() && !await File(path).exists()) {
      await backup.rename(path);
    }
  }

  /// Copies an unencrypted database into an encrypted one with
  /// `sqlcipher_export`, then swaps the files.
  static Future<void> _encryptIfPlain(String path, String key) async {
    final file = File(path);
    if (!await file.exists() || !await _isPlainSqlite(file)) return;

    final temp = _tempPath(path);
    await _deleteWithSidecars(temp);

    final plain = await _openPlain(path);
    try {
      if (!await _hasCipher(plain)) {
        _warnNoCipher();
        return;
      }
      final version =
          Sqflite.firstIntValue(await plain.rawQuery('PRAGMA user_version')) ??
              0;
      final quoted = temp.replaceAll("'", "''");
      await plain.execute("ATTACH DATABASE '$quoted' AS encrypted KEY '$key'");
      await plain.rawQuery("SELECT sqlcipher_export('encrypted')");
      await plain.execute('PRAGMA encrypted.user_version = $version');
      await plain.execute('DETACH DATABASE encrypted');
    } finally {
      await plain.close();
    }

    // Swap: original -> backup, encrypted -> original, then drop the backup.
    final backup = _backupPath(path);
    await _deleteWithSidecars(backup);
    await file.rename(backup);
    await _deleteSidecars(path);
    await File(temp).rename(path);
    await _deleteWithSidecars(backup);
    _log.i('Encrypted ${p.basename(path)}');
  }

  static Future<void> _deleteSidecars(String path) async {
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final f = File('$path$suffix');
      if (await f.exists()) await f.delete();
    }
  }

  static Future<void> _deleteWithSidecars(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
    await _deleteSidecars(path);
  }
}

/// Runs inside the FFI database isolate: use SQLCipher instead of plain
/// SQLite when the system has it.
void _loadSqlCipherLibrary() {
  final candidates = Platform.isLinux
      ? const ['libsqlcipher.so.0', 'libsqlcipher.so']
      : Platform.isWindows
          ? const ['sqlcipher.dll']
          : const <String>[];
  for (final name in candidates) {
    try {
      final library = DynamicLibrary.open(name);
      open.overrideForAll(() => library);
      return;
    } catch (_) {
      // Try the next name; fall back to the bundled SQLite.
    }
  }
}
