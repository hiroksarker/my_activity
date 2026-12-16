import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../core/storage/secure_database.dart';
import '../models/document.dart';

/// Stores the user's documents: metadata in SQLite and the files in the
/// app's documents folder.
///
/// This used to be a demo that always showed two fake documents, and it was
/// never registered in `main.dart`, so opening the Documents screen crashed
/// with a ProviderNotFoundException.
class DocumentProvider extends ChangeNotifier {
  DocumentProvider({
    Future<Database> Function()? openDb,
    Future<Directory> Function()? storageDir,
  })  : _openDb = openDb ?? _defaultOpen,
        _storageDir = storageDir ?? _defaultStorageDir;

  final Future<Database> Function() _openDb;
  final Future<Directory> Function() _storageDir;
  Database? _db;

  List<Document> _documents = [];
  bool _isLoading = false;
  String? _error;

  List<Document> get documents => _documents;
  bool get isLoading => _isLoading;
  String? get error => _error;

  static const _table = 'documents';

  static Future<Database> _defaultOpen() async => SecureDatabase.open(
        'documents_library.db',
        version: 1,
        onCreate: (db, _) => createTable(db),
      );

  static Future<Directory> _defaultStorageDir() async {
    final base = await getApplicationDocumentsDirectory();
    return Directory(p.join(base.path, 'documents'));
  }

  @visibleForTesting
  static Future<void> createTable(Database db) => db.execute('''
        CREATE TABLE IF NOT EXISTS $_table (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tripId INTEGER NOT NULL DEFAULT 0,
          type TEXT NOT NULL,
          filePath TEXT NOT NULL,
          description TEXT NOT NULL,
          createdAt TEXT NOT NULL,
          updatedAt TEXT,
          uploadedBy TEXT,
          mimeType TEXT,
          fileSize INTEGER
        )
      ''');

  Future<Database> get _database async => _db ??= await _openDb();

  Future<void> loadAllDocuments() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final db = await _database;
      final rows = await db.query(_table, orderBy: 'createdAt DESC');
      _documents = rows.map(Document.fromMap).toList();
    } catch (e) {
      _error = 'Failed to load documents: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Copies [sourcePath] into app storage and saves it as a document.
  Future<Document> addFile(String sourcePath, {String? name}) async {
    final source = File(sourcePath);
    final dir = await _storageDir();
    await dir.create(recursive: true);

    final ext = p.extension(sourcePath).toLowerCase();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final copy = await source.copy(p.join(dir.path, '$stamp$ext'));
    final displayName = (name == null || name.trim().isEmpty)
        ? p.basename(sourcePath)
        : name.trim();

    final doc = Document(
      tripId: 0,
      type: typeForExtension(ext),
      filePath: copy.path,
      description: displayName,
      mimeType: mimeForExtension(ext),
      fileSize: await copy.length(),
    );
    return addDocument(doc);
  }

  Future<Document> addDocument(Document document) async {
    try {
      final db = await _database;
      final map = document.toMap()..remove('id');
      final id = await db.insert(_table, map);
      final saved = document.copyWith(id: id);
      _documents = [saved, ..._documents];
      _error = null;
      notifyListeners();
      return saved;
    } catch (e) {
      _error = 'Failed to add document: $e';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> renameDocument(int id, String name) async {
    final db = await _database;
    final now = DateTime.now();
    await db.update(
      _table,
      {'description': name.trim(), 'updatedAt': now.toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
    _documents = [
      for (final d in _documents)
        d.id == id ? d.copyWith(description: name.trim(), updatedAt: now) : d,
    ];
    notifyListeners();
  }

  /// Deletes the record and its stored file.
  Future<void> deleteDocument(int id, [int? tripId]) async {
    try {
      final db = await _database;
      final doc = _documents.where((d) => d.id == id).firstOrNull;
      await db.delete(_table, where: 'id = ?', whereArgs: [id]);
      if (doc != null) {
        final file = File(doc.filePath);
        if (await file.exists()) await file.delete();
      }
      _documents = _documents.where((d) => d.id != id).toList();
      notifyListeners();
    } catch (e) {
      _error = 'Failed to delete document: $e';
      notifyListeners();
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  static String typeForExtension(String ext) {
    switch (ext.replaceFirst('.', '').toLowerCase()) {
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'webp':
      case 'heic':
        return 'Image';
      case 'pdf':
        return 'PDF';
      case 'doc':
      case 'docx':
        return 'DOC';
      case 'xls':
      case 'xlsx':
        return 'XLS';
      default:
        return 'File';
    }
  }

  static String? mimeForExtension(String ext) {
    switch (ext.replaceFirst('.', '').toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      case 'heic':
        return 'image/heic';
      case 'pdf':
        return 'application/pdf';
      default:
        return null;
    }
  }
}
