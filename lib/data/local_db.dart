import 'dart:io';
import 'dart:math';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../models/book.dart';

String newLocalId() => '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(0xFFFFFF)}';

const _syncFolderKey = 'spine_sync_folder';

/// The local, on-device SQLite database - the primary store for everything
/// beyond what spine-backend's note mirror knows about (rating, review,
/// dates, series, format, cached cover/spine metadata). Every write also
/// checkpoints and copies the DB into a user-chosen folder, for Syncthing
/// to carry to the NAS - same pattern as Fork.
class LocalDb {
  LocalDb._();
  static final LocalDb instance = LocalDb._();

  Database? _db;
  static const int _version = 1;

  Future<Database> get _database async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'spine.db');
    return openDatabase(
      path,
      version: _version,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE books (
            id TEXT PRIMARY KEY,
            note_line_key TEXT,
            title TEXT NOT NULL,
            author TEXT NOT NULL,
            status TEXT NOT NULL,
            genre TEXT NOT NULL,
            rating REAL,
            review TEXT,
            date_started TEXT,
            date_finished TEXT,
            series TEXT,
            format TEXT,
            cover_url TEXT,
            spine_color TEXT,
            page_count INTEGER,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            note_sync_pending INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute(
          'CREATE UNIQUE INDEX idx_books_note_line_key ON books(note_line_key)',
        );
      },
    );
  }

  Book _bookFromRow(Map<String, Object?> row) {
    return Book(
      id: row['id'] as String,
      noteLineKey: row['note_line_key'] as String?,
      title: row['title'] as String,
      author: row['author'] as String,
      status: statusFromJson(row['status'] as String),
      genre: row['genre'] as String,
      rating: row['rating'] as double?,
      review: row['review'] as String?,
      dateStarted: row['date_started'] != null ? DateTime.parse(row['date_started'] as String) : null,
      dateFinished: row['date_finished'] != null ? DateTime.parse(row['date_finished'] as String) : null,
      series: row['series'] as String?,
      format: row['format'] as String?,
      coverUrl: row['cover_url'] as String?,
      spineColor: row['spine_color'] as String?,
      pageCount: row['page_count'] as int?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      noteSyncPending: (row['note_sync_pending'] as int) == 1,
    );
  }

  Map<String, Object?> _bookToRow(Book book) => {
    'id': book.id,
    'note_line_key': book.noteLineKey,
    'title': book.title,
    'author': book.author,
    'status': statusToJson(book.status),
    'genre': book.genre,
    'rating': book.rating,
    'review': book.review,
    'date_started': book.dateStarted?.toIso8601String(),
    'date_finished': book.dateFinished?.toIso8601String(),
    'series': book.series,
    'format': book.format,
    'cover_url': book.coverUrl,
    'spine_color': book.spineColor,
    'page_count': book.pageCount,
    'created_at': book.createdAt.toIso8601String(),
    'updated_at': book.updatedAt.toIso8601String(),
    'note_sync_pending': book.noteSyncPending ? 1 : 0,
  };

  Future<List<Book>> getAllBooks() async {
    final db = await _database;
    final rows = await db.query('books', orderBy: 'title COLLATE NOCASE');
    return rows.map(_bookFromRow).toList();
  }

  Future<Book?> findByNoteLineKey(String noteLineKey) async {
    final db = await _database;
    final rows = await db.query('books', where: 'note_line_key = ?', whereArgs: [noteLineKey], limit: 1);
    if (rows.isEmpty) return null;
    return _bookFromRow(rows.first);
  }

  /// Insert or replace, then checkpoint+copy to the sync folder if set.
  Future<void> saveBook(Book book) async {
    final db = await _database;
    await db.insert('books', _bookToRow(book), conflictAlgorithm: ConflictAlgorithm.replace);
    await _backupToSyncFolder();
  }

  Future<void> deleteBook(String id) async {
    final db = await _database;
    await db.delete('books', where: 'id = ?', whereArgs: [id]);
    await _backupToSyncFolder();
  }

  Future<List<String>> getAllGenres() async {
    final db = await _database;
    final rows = await db.rawQuery('SELECT DISTINCT genre FROM books WHERE genre != "" ORDER BY genre COLLATE NOCASE');
    return rows.map((r) => r['genre'] as String).toList();
  }

  // --- Sync folder (Syncthing target) ---

  Future<String?> getSyncFolder() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_syncFolderKey);
  }

  Future<void> setSyncFolder(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_syncFolderKey, path);
    await _backupToSyncFolder();
  }

  /// Replaces the local database with a backup copy (e.g. after a
  /// reinstall). Closes the current connection first - sqflite/SQLite both
  /// hold file handles that a raw overwrite would otherwise corrupt.
  Future<void> restoreFromFile(String sourcePath) async {
    await _db?.close();
    _db = null;

    final dbPath = await getDatabasesPath();
    final dest = File(p.join(dbPath, 'spine.db'));
    // Drop any WAL/SHM sidecars from the pre-restore DB so the restored
    // file opens cleanly instead of replaying stale WAL frames over it.
    for (final suffix in ['-wal', '-shm']) {
      final f = File('${dest.path}$suffix');
      if (f.existsSync()) f.deleteSync();
    }
    await File(sourcePath).copy(dest.path);

    // Re-open so subsequent calls see the restored data immediately.
    _db = await _open();
  }

  Future<bool> hasStoragePermission() async {
    if (await Permission.manageExternalStorage.isGranted) return true;
    if (await Permission.storage.isGranted) return true;
    return false;
  }

  Future<bool> requestStoragePermission() async {
    final manage = await Permission.manageExternalStorage.request();
    if (manage.isGranted) return true;
    final legacy = await Permission.storage.request();
    return legacy.isGranted;
  }

  Future<void> _backupToSyncFolder() async {
    final folder = await getSyncFolder();
    if (folder == null || folder.isEmpty) return;
    if (!await hasStoragePermission()) return;

    final db = await _database;
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');

    final dir = Directory(folder);
    if (!dir.existsSync()) dir.createSync(recursive: true);

    final dbPath = await getDatabasesPath();
    final src = File(p.join(dbPath, 'spine.db'));
    final dst = File(p.join(folder, 'spine.db'));
    // writeAsBytes, not File.copy - copy preserves source mtime on
    // Android's FUSE filesystem.
    await dst.writeAsBytes(await src.readAsBytes(), flush: true);
  }
}
