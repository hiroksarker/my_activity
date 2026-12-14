import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/settings/services/storage_usage.dart';

void main() {
  test('measures databases and files without counting twice', () async {
    final root = await Directory.systemTemp.createTemp('storage_test');
    addTearDown(() => root.delete(recursive: true));
    final docs = Directory('${root.path}/docs')..createSync();
    final dbs = Directory('${docs.path}/databases')..createSync();
    File('${dbs.path}/a.db').writeAsBytesSync(List.filled(1000, 0));
    File('${docs.path}/photo.jpg').writeAsBytesSync(List.filled(500, 0));

    final usage = await StorageUsage.measure(databases: dbs, files: docs);
    expect(usage.databasesBytes, 1000);
    expect(usage.filesBytes, 500);
    expect(usage.totalBytes, 1500);
  });

  test('missing folders count as zero', () async {
    final usage = await StorageUsage.measure(
      databases: Directory('/does/not/exist/db'),
      files: Directory('/does/not/exist/files'),
    );
    expect(usage.totalBytes, 0);
  });

  test('formats sizes', () {
    expect(StorageUsage.format(512), '512 B');
    expect(StorageUsage.format(2048), '2.0 KB');
    expect(StorageUsage.format(5 * 1024 * 1024), '5.0 MB');
    expect(StorageUsage.format(300 * 1024 * 1024), '300 MB');
  });
}
