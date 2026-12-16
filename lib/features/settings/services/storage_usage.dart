import 'dart:io';

import 'package:path_provider/path_provider.dart';
import '../../../core/storage/secure_database.dart';

/// How much space the app uses on the device, split into parts.
class StorageUsage {
  final int databasesBytes;
  final int filesBytes;

  const StorageUsage({required this.databasesBytes, required this.filesBytes});

  int get totalBytes => databasesBytes + filesBytes;

  /// Reads the real sizes: SQLite databases plus saved files (documents,
  /// profile photos) in the app's documents folder.
  static Future<StorageUsage> load() async {
    final dbDir = Directory(await SecureDatabase.databasesPath());
    final filesDir = await getApplicationDocumentsDirectory();
    return measure(databases: dbDir, files: filesDir);
  }

  static Future<StorageUsage> measure({
    required Directory databases,
    required Directory files,
  }) async {
    final dbBytes = await directorySize(databases);
    // The databases folder can sit inside the documents folder (iOS), so
    // don't count it twice.
    final overlap = databases.absolute.path.startsWith(files.absolute.path)
        ? dbBytes
        : 0;
    final fileBytes = await directorySize(files) - overlap;
    return StorageUsage(
      databasesBytes: dbBytes,
      filesBytes: fileBytes < 0 ? 0 : fileBytes,
    );
  }

  static Future<int> directorySize(Directory dir) async {
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } on FileSystemException {
          // A file can disappear while we walk the folder.
        }
      }
    }
    return total;
  }

  static String format(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB'];
    var value = bytes / 1024;
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(value < 10 ? 1 : 0)} ${units[unit]}';
  }
}
