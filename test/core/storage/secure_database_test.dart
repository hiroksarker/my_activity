import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/core/storage/secure_database.dart';
import 'package:my_activity/core/storage/secure_store.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// These tests use the real SQLCipher library through FFI, so they only run
/// where it is installed (Linux: `apt install libsqlcipher-dev`).
bool _hasSqlCipher() {
  if (!Platform.isLinux) return false;
  for (final name in ['libsqlcipher.so.0', 'libsqlcipher.so']) {
    try {
      DynamicLibrary.open(name);
      return true;
    } catch (_) {}
  }
  return false;
}

const _header = 'SQLite format 3\u0000';

Future<bool> _isPlain(String path) async {
  final bytes = await File(path).openRead(0, _header.length).first;
  return String.fromCharCodes(bytes) == _header;
}

void main() {
  final skip = _hasSqlCipher() ? false : 'SQLCipher library not installed';
  late MemorySecureStore store;
  late String dir;
  const name = 'secure_database_test.db';

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    store = MemorySecureStore();
    SecureStore.instance = store;
    dir = await SecureDatabase.databasesPath();
    await Directory(dir).create(recursive: true);
    for (final f in Directory(dir).listSync()) {
      if (p.basename(f.path).startsWith(name)) f.deleteSync();
    }
  });

  test('a new database is encrypted and the key is kept in secure storage',
      () async {
    final db =
        await SecureDatabase.open(name, version: 1, onCreate: (db, _) async {
      await db.execute('CREATE TABLE t (v TEXT)');
      await db.insert('t', {'v': 'secret'});
    });
    await db.close();

    final path = p.join(dir, name);
    expect(await _isPlain(path), isFalse);
    expect(store.values[SecureDatabase.keyName], matches(r'^[0-9a-f]{64}$'));
    expect(await File(path).readAsString(encoding: latin1),
        isNot(contains('secret')));

    // Opens again with the same key.
    final again = await SecureDatabase.open(name, version: 1);
    expect(await again.query('t'), [
      {'v': 'secret'}
    ]);
    await again.close();
  }, skip: skip);

  test('an unencrypted database from an older build is converted', () async {
    final path = p.join(dir, name);
    final plain = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
            version: 7,
            onCreate: (db, _) async {
              await db.execute('CREATE TABLE t (v TEXT)');
              await db.insert('t', {'v': 'old data'});
            }));
    await plain.close();
    expect(await _isPlain(path), isTrue);

    var upgraded = false;
    final db = await SecureDatabase.open(name,
        version: 7, onUpgrade: (_, __, ___) async => upgraded = true);
    expect(await db.query('t'), [
      {'v': 'old data'}
    ]);
    expect(await db.getVersion(), 7);
    expect(upgraded, isFalse, reason: 'the schema version must be kept');
    await db.close();

    expect(await _isPlain(path), isFalse);
    expect(File('$path.plain-backup').existsSync(), isFalse);
    expect(File('$path.encrypting').existsSync(), isFalse);
  }, skip: skip);
}
