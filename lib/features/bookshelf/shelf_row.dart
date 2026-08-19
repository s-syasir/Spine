import 'package:flutter/material.dart';
import '../../models/book.dart';
import 'spine_widget.dart';

const double _ledgeHeight = 12;

/// Greedily packs books left-to-right into rows that each fit within
/// [maxWidth] - a book never splits across two shelf layers, and a genre
/// with more books than fit on one shelf naturally continues onto
/// however many more layers it needs.
List<List<Book>> _packRows(List<Book> books, double maxWidth) {
  final rows = <List<Book>>[];
  var current = <Book>[];
  var currentWidth = 0.0;

  for (final book in books) {
    final width = spineWidthFor(book.pageCount) + 1; // + the widget's own margin
    if (current.isNotEmpty && currentWidth + width > maxWidth) {
      rows.add(current);
      current = [];
      currentWidth = 0;
    }
    current.add(book);
    currentWidth += width;
  }
  if (current.isNotEmpty) rows.add(current);
  return rows;
}

/// One physical shelf layer: a row of spines resting on a painted wooden
/// ledge, sized to exactly the books on it (not the full shelf width) so
/// a half-full layer doesn't stretch its ledge across empty space.
class _ShelfLayer extends StatelessWidget {
  final List<Book> books;
  final void Function(Book) onTapBook;
  final void Function(Book) onLongPressBook;
  final Set<String> selectedIds;

  const _ShelfLayer({
    required this.books,
    required this.onTapBook,
    required this.onLongPressBook,
    required this.selectedIds,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final book in books)
              SpineWidget(
                book: book,
                onTap: () => onTapBook(book),
                onLongPress: () => onLongPressBook(book),
                selected: selectedIds.contains(book.id),
              ),
          ],
        ),
        Container(
          height: _ledgeHeight,
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF9C6B3E), Color(0xFF6B4423)],
            ),
            borderRadius: BorderRadius.circular(1),
            boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 3))],
          ),
        ),
      ],
    );
  }
}

/// A genre's full set of shelf layers - as many as needed to fit every
/// book in that genre at a reasonable spine width, each its own ledge.
class GenreShelf extends StatelessWidget {
  final String genre;
  final List<Book> books;
  final bool collapsed;
  final VoidCallback onToggle;
  final void Function(Book) onTapBook;
  final void Function(Book) onLongPressBook;
  final Set<String> selectedIds;
  final VoidCallback onShare;

  const GenreShelf({
    super.key,
    required this.genre,
    required this.books,
    required this.collapsed,
    required this.onToggle,
    required this.onTapBook,
    required this.onLongPressBook,
    required this.selectedIds,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rows = collapsed ? const <List<Book>>[] : _packRows(books, constraints.maxWidth);
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(2, 10, 4, 6),
                  child: Row(
                    children: [
                      Icon(
                        collapsed ? Icons.chevron_right : Icons.expand_more,
                        size: 20,
                        color: Colors.grey.shade700,
                      ),
                      Text(genre, style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(width: 8),
                      Text(
                        '${books.length}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(Icons.share_outlined, size: 18, color: Colors.grey.shade700),
                        tooltip: 'Share this shelf',
                        visualDensity: VisualDensity.compact,
                        onPressed: onShare,
                      ),
                    ],
                  ),
                ),
              ),
              for (final row in rows)
                _ShelfLayer(
                  books: row,
                  onTapBook: onTapBook,
                  onLongPressBook: onLongPressBook,
                  selectedIds: selectedIds,
                ),
            ],
          ),
        );
      },
    );
  }
}
