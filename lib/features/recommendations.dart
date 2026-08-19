import 'dart:math';
import '../models/book.dart';

/// Other books in your shelves that share a genre with [book] - purely
/// on-device, no network. Rated books surface first (you already know you
/// like them), then by title. Mirrors Fork's genre-overlap principle, but
/// scoped to a single selected book rather than a standing "recommended
/// for you" list, since there's no equivalent to price tier/location for
/// books to generalize a taste profile from.
List<Book> similarInShelves(List<Book> allBooks, Book book, {int limit = 10}) {
  if (book.genre.isEmpty) return [];

  final matches = allBooks.where((b) => b.id != book.id && b.genre == book.genre).toList();
  matches.sort((a, b) {
    final aRated = a.rating != null;
    final bRated = b.rating != null;
    if (aRated != bRated) return aRated ? -1 : 1;
    if (aRated && bRated) return b.rating!.compareTo(a.rating!);
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });
  return matches.take(limit).toList();
}

/// One random pick from Want to Read, optionally scoped to a genre - "I
/// can't decide what to read next" solved by not deciding at all.
Book? surpriseBook(List<Book> allBooks, {String? genre}) {
  final candidates = allBooks
      .where((b) => b.status == Status.wantToRead && (genre == null || genre.isEmpty || b.genre == genre))
      .toList();
  if (candidates.isEmpty) return null;
  return candidates[Random().nextInt(candidates.length)];
}
