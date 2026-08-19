import 'package:flutter_test/flutter_test.dart';
import 'package:spine/features/recommendations.dart';
import 'package:spine/models/book.dart';

Book _book({
  required String id,
  required String title,
  required String genre,
  double? rating,
  Status status = Status.wantToRead,
}) {
  final now = DateTime(2026, 1, 1);
  return Book(
    id: id,
    noteLineKey: null,
    title: title,
    author: '',
    status: status,
    genre: genre,
    rating: rating,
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
  );
}

void main() {
  test('similarInShelves matches on genre, excludes the book itself', () {
    final target = _book(id: '1', title: 'Zero to One', genre: 'Business');
    final books = [
      target,
      _book(id: '2', title: 'Good to Great', genre: 'Business'),
      _book(id: '3', title: 'Dune', genre: 'Sci-Fi'),
    ];

    final result = similarInShelves(books, target);
    expect(result.map((b) => b.id), ['2']);
  });

  test('similarInShelves ranks rated books first, then alphabetically', () {
    final target = _book(id: '1', title: 'Zero to One', genre: 'Business');
    final books = [
      target,
      _book(id: '2', title: 'Zebra Strategy', genre: 'Business'),
      _book(id: '3', title: 'Antifragile', genre: 'Business', rating: 4),
      _book(id: '4', title: 'Built to Last', genre: 'Business'),
    ];

    final result = similarInShelves(books, target);
    expect(result.map((b) => b.id), ['3', '4', '2']);
  });

  test('similarInShelves returns nothing for an uncategorized book', () {
    final target = _book(id: '1', title: 'Mystery Book', genre: '');
    final books = [target, _book(id: '2', title: 'Another', genre: '')];

    expect(similarInShelves(books, target), isEmpty);
  });

  test('similarInShelves respects the limit', () {
    final target = _book(id: '0', title: 'Target', genre: 'Business');
    final books = [
      target,
      for (var i = 1; i <= 15; i++) _book(id: '$i', title: 'Book $i', genre: 'Business'),
    ];

    expect(similarInShelves(books, target, limit: 5), hasLength(5));
  });

  test('surpriseBook only picks from Want to Read', () {
    final books = [
      _book(id: '1', title: 'A', genre: 'Business', status: Status.finished),
      _book(id: '2', title: 'B', genre: 'Business', status: Status.reading),
      _book(id: '3', title: 'C', genre: 'Business'),
    ];

    expect(surpriseBook(books)?.id, '3');
  });

  test('surpriseBook scoped to a genre only picks from that genre', () {
    final books = [
      _book(id: '1', title: 'A', genre: 'Business'),
      _book(id: '2', title: 'B', genre: 'Fantasy'),
      _book(id: '3', title: 'C', genre: 'Fantasy'),
    ];

    for (var i = 0; i < 10; i++) {
      expect(surpriseBook(books, genre: 'Fantasy')?.genre, 'Fantasy');
    }
  });

  test('surpriseBook returns null when there are no candidates', () {
    final books = [_book(id: '1', title: 'A', genre: 'Business', status: Status.finished)];
    expect(surpriseBook(books), isNull);
  });
}
