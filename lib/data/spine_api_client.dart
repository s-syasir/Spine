import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/book.dart';
import 'app_settings.dart';

/// Thrown for anything that means "couldn't reach spine-backend at all"
/// (DNS failure, connection refused, timeout) — as opposed to a request
/// that reached the backend but got an error response.
class SpineOfflineException implements Exception {
  @override
  String toString() => "Can't reach spine-backend — check you're on Tailscale (or wherever it's reachable from)";
}

class SpineApiException implements Exception {
  final String message;
  SpineApiException(this.message);
  @override
  String toString() => message;
}

const _requestTimeout = Duration(seconds: 10);

class SpineApiClient {
  final SpineSettings settings;
  SpineApiClient(this.settings);

  Uri _uri(String path) => Uri.parse('${settings.backendUrl}$path');

  Map<String, String> get _headers => {
    'Authorization': 'Bearer ${settings.token}',
    'Content-Type': 'application/json',
  };

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(_requestTimeout);
    } on SocketException {
      throw SpineOfflineException();
    } on TimeoutException {
      throw SpineOfflineException();
    } on http.ClientException {
      throw SpineOfflineException();
    }
  }

  void _checkOk(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    Map<String, dynamic>? body;
    try {
      body = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {}
    throw SpineApiException(body?['error'] as String? ?? 'spine-backend error ${res.statusCode}');
  }

  /// The note-side view: title/author/status/genre only. Used to detect
  /// entries hand-added in Joplin that the local database doesn't have yet.
  Future<List<NoteBook>> getNoteBooks() async {
    final res = await _send(() => http.get(_uri('/books'), headers: _headers));
    _checkOk(res);
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['books'] as List<dynamic>).map((e) => NoteBook.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Pushes a book's title/author/status/genre into the note. Returns the
  /// note-side id (spine-backend's derived slug) for linking back via
  /// [Book.noteLineKey].
  Future<String> pushEntry(NoteBook book, {String? existingNoteLineKey}) async {
    final res = existingNoteLineKey == null
        ? await _send(() => http.post(_uri('/books'), headers: _headers, body: jsonEncode(book.toJson())))
        : await _send(
            () => http.patch(_uri('/books/$existingNoteLineKey'), headers: _headers, body: jsonEncode(book.toJson())),
          );
    _checkOk(res);
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['book'] as Map<String, dynamic>)['id'] as String;
  }

  Future<void> deleteEntry(String noteLineKey) async {
    final res = await _send(() => http.delete(_uri('/books/$noteLineKey'), headers: _headers));
    if (res.statusCode == 404) return;
    _checkOk(res);
  }

  /// Free, no-key Open Library lookup - cover URL + median page count
  /// (used to size the spine's width).
  Future<({String? coverUrl, int? pageCount})> lookupBook(String title, String author) async {
    final res = await _send(
      () => http.post(_uri('/lookup'), headers: _headers, body: jsonEncode({'title': title, 'author': author})),
    );
    _checkOk(res);
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (coverUrl: data['coverUrl'] as String?, pageCount: data['pageCount'] as int?);
  }

  /// The internet half of Spine's two-pronged recommendations - other
  /// books Open Library files under this genre, regardless of whether
  /// they're in your collection (the app filters those out itself, since
  /// the backend doesn't know your library).
  Future<List<DiscoveredBook>> discoverByGenre(String genre) async {
    final res = await _send(
      () => http.get(_uri('/discover?genre=${Uri.encodeQueryComponent(genre)}'), headers: _headers),
    );
    _checkOk(res);
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['books'] as List<dynamic>)
        .map((e) => DiscoveredBook.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Barcode scanner lookup - a real ISBN, not a title/author guess, so
  /// this hits Open Library's dedicated books API instead of [lookupBook]'s
  /// fuzzy search. Returns null for a 404 (no book found for that ISBN)
  /// rather than throwing, since that's an expected outcome (a mis-scan,
  /// or a book Open Library just doesn't have), not a real error.
  Future<IsbnBook?> lookupByIsbn(String isbn) async {
    final res = await _send(() => http.get(_uri('/lookup-isbn?isbn=$isbn'), headers: _headers));
    if (res.statusCode == 404) return null;
    _checkOk(res);
    return IsbnBook.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }
}

class IsbnBook {
  final String title;
  final String author;
  final String? coverUrl;
  final int? pageCount;

  const IsbnBook({required this.title, required this.author, required this.coverUrl, required this.pageCount});

  factory IsbnBook.fromJson(Map<String, dynamic> json) => IsbnBook(
    title: json['title'] as String,
    author: json['author'] as String? ?? '',
    coverUrl: json['coverUrl'] as String?,
    pageCount: json['pageCount'] as int?,
  );
}

class DiscoveredBook {
  final String title;
  final String author;
  final String? coverUrl;

  const DiscoveredBook({required this.title, required this.author, required this.coverUrl});

  factory DiscoveredBook.fromJson(Map<String, dynamic> json) => DiscoveredBook(
    title: json['title'] as String,
    author: json['author'] as String? ?? '',
    coverUrl: json['coverUrl'] as String?,
  );
}
