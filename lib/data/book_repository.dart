import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:palette_generator/palette_generator.dart';
import '../models/book.dart';
import 'app_settings.dart';
import 'last_synced.dart';
import 'local_db.dart';
import 'spine_api_client.dart';

String _colorToHex(Color c) =>
    '#${(c.a * 255).round().toRadixString(16).padLeft(2, '0')}'
    '${(c.r * 255).round().toRadixString(16).padLeft(2, '0')}'
    '${(c.g * 255).round().toRadixString(16).padLeft(2, '0')}'
    '${(c.b * 255).round().toRadixString(16).padLeft(2, '0')}'
        .substring(2); // drop the alpha byte - spines are always opaque

class BookRepository extends StateNotifier<AsyncValue<List<Book>>> {
  final SpineSettings settings;
  final Ref ref;
  late SpineApiClient _client;
  bool _canReachBackend = false;
  bool _refreshing = false;

  BookRepository(this.settings, this.ref) : super(const AsyncValue.loading()) {
    _client = SpineApiClient(settings);
    _canReachBackend = settings.isConfigured;
    _reload();
    if (_canReachBackend) refresh();
  }

  Future<void> _reload() async {
    final books = await LocalDb.instance.getAllBooks();
    if (mounted) state = AsyncValue.data(books);
  }

  Future<List<String>> getAllGenres() => LocalDb.instance.getAllGenres();

  /// The internet half of recommendations - other books Open Library
  /// files under this genre. Returns nothing if the backend can't be
  /// reached rather than throwing, since this is a "nice to have" browse
  /// action, not core functionality.
  Future<List<DiscoveredBook>> discoverByGenre(String genre) async {
    if (!_canReachBackend) return [];
    try {
      return await _client.discoverByGenre(genre);
    } catch (_) {
      return [];
    }
  }

  /// Barcode scanner lookup - lets the Add Book flow throw the exception
  /// (offline, no match, etc.) so the caller can show a real error instead
  /// of a silent no-op, unlike [discoverByGenre]'s best-effort browsing.
  Future<IsbnBook?> lookupByIsbn(String isbn) => _client.lookupByIsbn(isbn);

  /// Pulls the note's title/author/status/genre for every book, upserts
  /// into the local DB, then enriches anything missing cover art.
  ///
  /// Status authority mirrors Fork's score/tier split: an unrated book is
  /// *note-authoritative* - its status just tracks whatever heading it's
  /// under in Joplin. Once it has a rating, it's *app-authoritative* - a
  /// mismatched note status gets overwritten (self-healed) rather than
  /// silently reverting a status change made in the app.
  Future<void> refresh() async {
    if (!_canReachBackend || _refreshing) return;
    _refreshing = true;
    try {
      final noteBooks = await _client.getNoteBooks();
      // Status/genre are baked into the note-line-key slug (spine-backend
      // regenerates it on every PATCH that changes either), so if a local
      // row's key ever falls out of sync with what the note currently
      // reports - a partial push, testing against a stale backend, etc. -
      // the entry below would look "new" and get duplicated. Match
      // title+author against orphaned local rows first and relink instead,
      // same fix as Fork's region-rename duplicate bug.
      final noteEntryIds = noteBooks.map((e) => e.id).toSet();
      final unclaimedOrphans = (await LocalDb.instance.getAllBooks())
          .where((b) => b.noteLineKey != null && !noteEntryIds.contains(b.noteLineKey))
          .toList();

      for (final entry in noteBooks) {
        final local = await LocalDb.instance.findByNoteLineKey(entry.id);
        final now = DateTime.now();
        if (local == null) {
          Book? orphan;
          for (final o in unclaimedOrphans) {
            if (o.title.trim().toLowerCase() == entry.title.trim().toLowerCase() &&
                o.author.trim().toLowerCase() == entry.author.trim().toLowerCase()) {
              orphan = o;
              break;
            }
          }
          if (orphan != null) {
            unclaimedOrphans.remove(orphan);
            await LocalDb.instance.saveBook(
              orphan.copyWith(
                noteLineKey: entry.id,
                genre: entry.genre,
                status: orphan.rating == null ? entry.status : orphan.status,
                updatedAt: now,
              ),
            );
            continue;
          }
          await LocalDb.instance.saveBook(
            Book(
              id: newLocalId(),
              noteLineKey: entry.id,
              title: entry.title,
              author: entry.author,
              status: entry.status,
              genre: entry.genre,
              rating: null,
              review: null,
              dateStarted: null,
              dateFinished: null,
              series: null,
              format: null,
              coverUrl: null,
              spineColor: null,
              pageCount: null,
              createdAt: now,
              updatedAt: now,
              noteSyncPending: false,
            ),
          );
        } else if (local.rating == null && local.status != entry.status) {
          // Unrated - note wins.
          await LocalDb.instance.saveBook(
            local.copyWith(title: entry.title, author: entry.author, status: entry.status, genre: entry.genre, updatedAt: now),
          );
        } else if (local.rating != null && local.status != entry.status) {
          // Rated - local wins, re-push to fix the note's heading.
          await LocalDb.instance.saveBook(
            local.copyWith(title: entry.title, author: entry.author, genre: entry.genre, updatedAt: now),
          );
          await _pushEntry(local.copyWith(title: entry.title, author: entry.author, genre: entry.genre));
        } else if (local.title != entry.title || local.author != entry.author || local.genre != entry.genre) {
          await LocalDb.instance.saveBook(
            local.copyWith(title: entry.title, author: entry.author, genre: entry.genre, updatedAt: now),
          );
        }
      }
      for (final pending in await _getSyncPending()) {
        await _pushEntry(pending);
      }
      await _reload();
      ref.read(lastSyncedProvider.notifier).state = DateTime.now();
      await _enrichMissingCovers();
    } catch (_) {
      // Offline or backend error - local data (if any) still shows; the
      // next successful refresh (pull-to-refresh, app resume) retries.
    } finally {
      _refreshing = false;
    }
  }

  Future<List<Book>> _getSyncPending() async {
    final books = await LocalDb.instance.getAllBooks();
    return books.where((b) => b.noteSyncPending).toList();
  }

  /// Pushes a book to the note - PATCHes an existing entry if it already
  /// has a [Book.noteLineKey], otherwise POSTs a new one and links the
  /// returned id back. On failure (offline/backend error), queues via
  /// `noteSyncPending` for the next successful [refresh] to retry.
  Future<void> _pushEntry(Book book) async {
    try {
      final id = await _client.pushEntry(
        NoteBook(
          id: book.noteLineKey ?? '',
          title: book.title,
          author: book.author,
          status: book.status,
          genre: book.genre,
        ),
        existingNoteLineKey: book.noteLineKey,
      );
      await LocalDb.instance.saveBook(
        book.copyWith(noteLineKey: id, noteSyncPending: false, updatedAt: DateTime.now()),
      );
    } catch (_) {
      await LocalDb.instance.saveBook(book.copyWith(noteSyncPending: true, updatedAt: DateTime.now()));
    }
  }

  /// Creates a new book locally and pushes it to the note. Returns the
  /// saved book (with its noteLineKey set, if the push succeeded).
  Future<Book> addBook({
    required String title,
    required String author,
    required Status status,
    required String genre,
    // Set when the book came from a barcode scan - the exact edition's
    // cover/page count, already fetched by the ISBN lookup. Passing these
    // through avoids [_enrichMissingCovers] re-searching by title/author
    // and possibly landing on a different edition's cover than the one
    // actually scanned.
    String? coverUrl,
    int? pageCount,
  }) async {
    final now = DateTime.now();
    final spineColor = coverUrl != null ? await _sampleSpineColor(coverUrl) : null;
    final book = Book(
      id: newLocalId(),
      noteLineKey: null,
      title: title,
      author: author,
      status: status,
      genre: genre,
      rating: null,
      review: null,
      dateStarted: status == Status.reading ? now : null,
      dateFinished: status == Status.finished ? now : null,
      series: null,
      format: null,
      coverUrl: coverUrl,
      spineColor: spineColor,
      pageCount: pageCount,
      createdAt: now,
      updatedAt: now,
      noteSyncPending: false,
    );
    await LocalDb.instance.saveBook(book);
    await _pushEntry(book);
    await _reload();
    unawaited(_enrichMissingCovers()); // don't block the UI on an Open Library round-trip; skips books that already have a cover
    final books = await LocalDb.instance.getAllBooks();
    return books.firstWhere((b) => b.id == book.id, orElse: () => book);
  }

  /// Changes a book's status. Once a book has a rating the app is
  /// status-authoritative (see [refresh]), so this always pushes to the
  /// note - if that fails (offline), it queues via `noteSyncPending` and
  /// retries on the next successful [refresh].
  Future<void> updateStatus(Book book, Status newStatus) async {
    final now = DateTime.now();
    var updated = book.copyWith(status: newStatus, updatedAt: now);
    if (newStatus == Status.reading && book.dateStarted == null) {
      updated = updated.copyWith(dateStarted: () => now);
    }
    if (newStatus == Status.finished && book.dateFinished == null) {
      updated = updated.copyWith(dateFinished: () => now);
    }
    await LocalDb.instance.saveBook(updated);
    await _pushEntry(updated);
    await _reload();
  }

  /// Rating never leaves the device - purely local, no note push.
  Future<void> updateRating(Book book, double? rating) async {
    await LocalDb.instance.saveBook(book.copyWith(rating: () => rating, updatedAt: DateTime.now()));
    await _reload();
  }

  /// Review never leaves the device - purely local, no note push.
  Future<void> updateReview(Book book, String? review) async {
    await LocalDb.instance.saveBook(book.copyWith(review: () => review, updatedAt: DateTime.now()));
    await _reload();
  }

  /// Series/format never leave the device - purely local, no note push.
  Future<void> updateSeries(Book book, String? series) async {
    await LocalDb.instance.saveBook(book.copyWith(series: () => series, updatedAt: DateTime.now()));
    await _reload();
  }

  Future<void> updateFormat(Book book, String? format) async {
    await LocalDb.instance.saveBook(book.copyWith(format: () => format, updatedAt: DateTime.now()));
    await _reload();
  }

  Future<void> _enrichMissingCovers() async {
    final books = await LocalDb.instance.getAllBooks();
    for (final book in books) {
      if (book.coverUrl != null) continue;
      try {
        final result = await _client.lookupBook(book.title, book.author);
        String? spineColor;
        if (result.coverUrl != null) {
          spineColor = await _sampleSpineColor(result.coverUrl!);
        }
        await LocalDb.instance.saveBook(
          book.copyWith(
            coverUrl: () => result.coverUrl ?? '',
            spineColor: () => spineColor,
            pageCount: () => result.pageCount,
            updatedAt: DateTime.now(),
          ),
        );
      } catch (_) {
        // A single lookup failing shouldn't block the rest of the shelf -
        // this book just falls back to a default spine color/width.
      }
      // Open Library doesn't publish a strict rate limit like Nominatim's,
      // but a large first-sync (dozens/hundreds of books) shouldn't hammer
      // it at full speed either - same spirit as Fork's geocoding queue.
      await Future.delayed(const Duration(milliseconds: 300));
    }
    await _reload();
  }

  Future<String?> _sampleSpineColor(String coverUrl) async {
    try {
      final palette = await PaletteGenerator.fromImageProvider(NetworkImage(coverUrl));
      final color = palette.dominantColor?.color ?? palette.vibrantColor?.color;
      return color != null ? _colorToHex(color) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> reloadLocal() => _reload();

  Future<void> deleteBook(Book book) async {
    if (book.noteLineKey != null && _canReachBackend) {
      try {
        await _client.deleteEntry(book.noteLineKey!);
      } catch (_) {
        // Local delete still proceeds - a note-side bullet left behind
        // just re-imports as a fresh unrated placeholder on next refresh,
        // same tradeoff Fork makes.
      }
    }
    await LocalDb.instance.deleteBook(book.id);
    await _reload();
  }
}

final bookRepositoryProvider = StateNotifierProvider<BookRepository, AsyncValue<List<Book>>>((ref) {
  final settings = ref.watch(settingsProvider);
  return BookRepository(settings, ref);
});
