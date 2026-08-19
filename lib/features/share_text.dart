import '../models/book.dart';

String _statusEmoji(Status status) {
  switch (status) {
    case Status.wantToRead:
      return '📝';
    case Status.reading:
      return '📖';
    case Status.finished:
      return '✅';
  }
}

/// A compact, shareable text card for one book - title, author, rating,
/// and (if there's one) the review.
String buildBookShareText(Book book) {
  final lines = <String>[];
  lines.add('${_statusEmoji(book.status)} ${book.title}');
  if (book.author.isNotEmpty) lines.add(book.author);

  final details = <String>[];
  if (book.rating != null) details.add('${book.rating!.toStringAsFixed(1)}/10');
  details.add(statusLabel(book.status));
  if (book.genre.isNotEmpty) details.add(book.genre);
  lines.add(details.join(' · '));

  if (book.review != null && book.review!.trim().isNotEmpty) {
    lines.add('"${book.review!.trim()}"');
  }

  return lines.join('\n');
}

/// A plain bulleted list for one genre-shelf (a single status+genre
/// combination, not the full bookcase) - title, author, and rating if set.
String buildGenreShareText(String genre, List<Book> books) {
  final lines = <String>['$genre (${books.length})', ''];
  for (final b in books) {
    final ratingSuffix = b.rating != null ? ' - ${b.rating!.toStringAsFixed(1)}/10' : '';
    final authorSuffix = b.author.isEmpty ? '' : ' by ${b.author}';
    lines.add('${_statusEmoji(b.status)} ${b.title}$authorSuffix$ratingSuffix');
  }
  return lines.join('\n').trim();
}
