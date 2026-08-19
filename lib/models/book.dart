enum Status { wantToRead, reading, finished }

Status statusFromJson(String value) {
  switch (value) {
    case 'want_to_read':
      return Status.wantToRead;
    case 'reading':
      return Status.reading;
    case 'finished':
      return Status.finished;
    default:
      return Status.wantToRead;
  }
}

String statusToJson(Status status) {
  switch (status) {
    case Status.wantToRead:
      return 'want_to_read';
    case Status.reading:
      return 'reading';
    case Status.finished:
      return 'finished';
  }
}

String statusLabel(Status status) {
  switch (status) {
    case Status.wantToRead:
      return 'Want to Read';
    case Status.reading:
      return 'Reading';
    case Status.finished:
      return 'Finished';
  }
}

/// A book as stored in the local SQLite database - the rich, primary
/// record. Only `title`/`author`/`status`/`genre` ever leave the device
/// (see [NoteBook]); everything else (rating, review, dates, series,
/// format, cover/page metadata) is local-only.
class Book {
  final String id;

  /// spine-backend's derived id (status|genre|title|author slug) for the
  /// note bullet this book is matched to. Null until the first successful
  /// push/pull sync links it to one.
  final String? noteLineKey;

  final String title;
  final String author;
  final Status status;
  final String genre;

  final double? rating;
  final String? review;
  final DateTime? dateStarted;
  final DateTime? dateFinished;
  final String? series;
  final String? format;

  /// Cached from spine-backend's Open Library lookup - null until fetched,
  /// or if no cover was found. Used to render the spine's front-cover flip
  /// side and to derive [spineColor].
  final String? coverUrl;

  /// Hex color (e.g. "#3a2a1e") sampled from [coverUrl]'s dominant color,
  /// cached locally so the shelf doesn't re-sample on every rebuild.
  final String? spineColor;

  /// Median page count from Open Library, used to size the spine's width.
  /// Null falls back to a default width.
  final int? pageCount;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// True if a local change hasn't been successfully pushed to
  /// spine-backend yet (e.g. saved while offline).
  final bool noteSyncPending;

  const Book({
    required this.id,
    required this.noteLineKey,
    required this.title,
    required this.author,
    required this.status,
    required this.genre,
    required this.rating,
    required this.review,
    required this.dateStarted,
    required this.dateFinished,
    required this.series,
    required this.format,
    required this.coverUrl,
    required this.spineColor,
    required this.pageCount,
    required this.createdAt,
    required this.updatedAt,
    required this.noteSyncPending,
  });

  Book copyWith({
    String? noteLineKey,
    String? title,
    String? author,
    Status? status,
    String? genre,
    double? Function()? rating,
    String? Function()? review,
    DateTime? Function()? dateStarted,
    DateTime? Function()? dateFinished,
    String? Function()? series,
    String? Function()? format,
    String? Function()? coverUrl,
    String? Function()? spineColor,
    int? Function()? pageCount,
    DateTime? updatedAt,
    bool? noteSyncPending,
  }) {
    return Book(
      id: id,
      noteLineKey: noteLineKey ?? this.noteLineKey,
      title: title ?? this.title,
      author: author ?? this.author,
      status: status ?? this.status,
      genre: genre ?? this.genre,
      rating: rating != null ? rating() : this.rating,
      review: review != null ? review() : this.review,
      dateStarted: dateStarted != null ? dateStarted() : this.dateStarted,
      dateFinished: dateFinished != null ? dateFinished() : this.dateFinished,
      series: series != null ? series() : this.series,
      format: format != null ? format() : this.format,
      coverUrl: coverUrl != null ? coverUrl() : this.coverUrl,
      spineColor: spineColor != null ? spineColor() : this.spineColor,
      pageCount: pageCount != null ? pageCount() : this.pageCount,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      noteSyncPending: noteSyncPending ?? this.noteSyncPending,
    );
  }
}

/// The lightweight shape spine-backend actually knows about - what's read
/// from GET /books and sent to POST/PATCH.
class NoteBook {
  final String id;
  final String title;
  final String author;
  final Status status;
  final String genre;

  const NoteBook({
    required this.id,
    required this.title,
    required this.author,
    required this.status,
    required this.genre,
  });

  factory NoteBook.fromJson(Map<String, dynamic> json) {
    return NoteBook(
      id: json['id'] as String,
      title: json['title'] as String,
      author: json['author'] as String? ?? '',
      status: statusFromJson(json['status'] as String? ?? 'want_to_read'),
      genre: json['genre'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'author': author,
    'status': statusToJson(status),
    'genre': genre,
  };
}
