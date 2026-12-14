import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/documents/providers/document_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('adds, renames, reloads and deletes a real file', () async {
    final tmp = await Directory.systemTemp.createTemp('docs_test');
    final source = File('${tmp.path}/passport.jpg')..writeAsBytesSync([1, 2, 3]);
    final storage = Directory('${tmp.path}/store');
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => DocumentProvider.createTable(db),
        ));

    final provider = DocumentProvider(
      openDb: () async => db,
      storageDir: () async => storage,
    );

    final doc = await provider.addFile(source.path);
    expect(doc.id, isNotNull);
    expect(doc.type, 'Image');
    expect(doc.fileSize, 3);
    expect(File(doc.filePath).existsSync(), isTrue);

    await provider.renameDocument(doc.id!, 'My passport');
    await provider.loadAllDocuments();
    expect(provider.documents.single.description, 'My passport');

    await provider.deleteDocument(doc.id!);
    expect(provider.documents, isEmpty);
    expect(File(doc.filePath).existsSync(), isFalse);

    await db.close();
    await tmp.delete(recursive: true);
  });
}
