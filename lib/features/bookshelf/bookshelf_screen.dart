import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../data/book_repository.dart';
import '../../data/selection.dart';
import '../../data/spine_api_client.dart';
import '../../models/book.dart';
import '../recommendations.dart';
import '../share_text.dart';
import '../star_rating.dart';
import 'shelf_row.dart';
import 'spine_widget.dart';

const _statusOrder = [Status.reading, Status.wantToRead, Status.finished];

enum BookSort { none, ratingDesc, titleAsc }

extension on BookSort {
  String get label => switch (this) {
    BookSort.none => 'Shelf order',
    BookSort.ratingDesc => 'Rating',
    BookSort.titleAsc => 'Title A-Z',
  };
}

class BookshelfScreen extends ConsumerStatefulWidget {
  const BookshelfScreen({super.key});

  @override
  ConsumerState<BookshelfScreen> createState() => _BookshelfScreenState();
}

class _BookshelfScreenState extends ConsumerState<BookshelfScreen> {
  // Collapsed-by-default is deliberately not the starting state - every
  // shelf/sub-shelf starts open, and collapsing is something the user
  // does per-session (not persisted), same spirit as a real bookcase you
  // don't "remember" closed.
  final Set<Status> _collapsedStatuses = {};
  final Set<String> _collapsedGenres = {};
  final _searchController = TextEditingController();
  String _query = '';
  BookSort _sort = BookSort.none;

  String _genreKey(Status status, String genre) => '${status.name}::$genre';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Book> _sorted(List<Book> books) {
    final sorted = [...books];
    switch (_sort) {
      case BookSort.none:
        break;
      case BookSort.ratingDesc:
        sorted.sort((a, b) {
          if (a.rating == null && b.rating == null) return 0;
          if (a.rating == null) return 1;
          if (b.rating == null) return -1;
          return b.rating!.compareTo(a.rating!);
        });
      case BookSort.titleAsc:
        sorted.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
    return sorted;
  }

  void _toggleSelection(Book book) {
    final notifier = ref.read(selectedBookIdsProvider.notifier);
    final current = {...notifier.state};
    current.contains(book.id) ? current.remove(book.id) : current.add(book.id);
    notifier.state = current;
  }

  @override
  Widget build(BuildContext context) {
    final booksAsync = ref.watch(bookRepositoryProvider);
    final selectedIds = ref.watch(selectedBookIdsProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(bookRepositoryProvider.notifier).refresh(),
      child: booksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text('$e'))]),
        data: (books) {
          if (books.isEmpty) {
            return ListView(
              children: const [
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('No books yet - add some to your Joplin list to see them here.')),
                ),
              ],
            );
          }

          final query = _query.trim().toLowerCase();
          final visibleBooks = query.isEmpty
              ? books
              : books
                    .where(
                      (b) => b.title.toLowerCase().contains(query) || b.author.toLowerCase().contains(query),
                    )
                    .toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: 'Search title or author...',
                          filled: true,
                          fillColor: Theme.of(context).colorScheme.surface,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                          isDense: true,
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                    const SizedBox(width: 4),
                    PopupMenuButton<BookSort>(
                      icon: const Icon(Icons.sort),
                      tooltip: 'Sort books within each shelf',
                      initialValue: _sort,
                      onSelected: (v) => setState(() => _sort = v),
                      itemBuilder: (context) => [
                        for (final s in BookSort.values) PopupMenuItem(value: s, child: Text(s.label)),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: visibleBooks.isEmpty
                    ? const Center(child: Text('No matches.'))
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        children: [
                          for (final status in _statusOrder)
                            ..._bookcase(context, status, visibleBooks, selectedIds, forceExpand: query.isNotEmpty),
                          const SizedBox(height: 24),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _bookcase(
    BuildContext context,
    Status status,
    List<Book> allBooks,
    Set<String> selectedIds, {
    required bool forceExpand,
  }) {
    final books = _sorted(allBooks.where((b) => b.status == status).toList());
    if (books.isEmpty) return const [];

    final byGenre = <String, List<Book>>{};
    for (final b in books) {
      byGenre.putIfAbsent(b.genre.isEmpty ? 'Uncategorized' : b.genre, () => []).add(b);
    }
    final genres = byGenre.keys.toList()..sort();
    final collapsed = !forceExpand && _collapsedStatuses.contains(status);

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 20, 0, 0),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() {
            collapsed ? _collapsedStatuses.remove(status) : _collapsedStatuses.add(status);
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(
              children: [
                Icon(collapsed ? Icons.chevron_right : Icons.expand_more),
                const SizedBox(width: 2),
                Text(statusLabel(status), style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(width: 8),
                Text('${books.length}', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey)),
              ],
            ),
          ),
        ),
      ),
      if (!collapsed)
        for (final genre in genres)
          GenreShelf(
            genre: genre,
            books: byGenre[genre]!,
            collapsed: !forceExpand && _collapsedGenres.contains(_genreKey(status, genre)),
            onToggle: () => setState(() {
              final key = _genreKey(status, genre);
              _collapsedGenres.contains(key) ? _collapsedGenres.remove(key) : _collapsedGenres.add(key);
            }),
            onTapBook: (book) {
              if (selectedIds.isNotEmpty) {
                _toggleSelection(book);
              } else {
                showBookDetail(context, book.id);
              }
            },
            onLongPressBook: _toggleSelection,
            selectedIds: selectedIds,
            onShare: () => Share.share(buildGenreShareText(genre, byGenre[genre]!)),
          ),
    ];
  }
}

/// Standalone so a similar-book row inside the detail sheet itself can
/// stack another sheet on top, not just the top-level shelf view.
void showBookDetail(BuildContext context, String bookId) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => _BookDetailSheet(bookId: bookId),
  );
}

class _BookDetailSheet extends ConsumerStatefulWidget {
  final String bookId;
  const _BookDetailSheet({required this.bookId});

  @override
  ConsumerState<_BookDetailSheet> createState() => _BookDetailSheetState();
}

const _formats = ['Physical', 'Ebook', 'Audiobook'];

class _BookDetailSheetState extends ConsumerState<_BookDetailSheet> {
  late final TextEditingController _reviewController;
  late final TextEditingController _seriesController;
  bool _reviewDirty = false;
  bool _seriesDirty = false;
  bool _shelfExpanded = false;
  bool _internetExpanded = false;
  Future<List<DiscoveredBook>>? _discoverFuture;
  final Set<String> _justAdded = {};

  @override
  void initState() {
    super.initState();
    final book = _findBook();
    _reviewController = TextEditingController(text: book?.review ?? '');
    _seriesController = TextEditingController(text: book?.series ?? '');
  }

  @override
  void dispose() {
    _reviewController.dispose();
    _seriesController.dispose();
    super.dispose();
  }

  Book? _findBook() {
    final books = ref.read(bookRepositoryProvider).valueOrNull ?? [];
    for (final b in books) {
      if (b.id == widget.bookId) return b;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(bookRepositoryProvider); // rebuild on rating/status updates
    final book = _findBook();
    if (book == null) return const SizedBox.shrink();

    final color = parseSpineColor(book.spineColor) ?? fallbackSpineColor(book.genre);

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: 20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: book.coverUrl != null && book.coverUrl!.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: book.coverUrl!,
                          width: 90,
                          height: 130,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => Container(width: 90, height: 130, color: color),
                          errorWidget: (_, _, _) => Container(width: 90, height: 130, color: color),
                        )
                      : Container(width: 90, height: 130, color: color),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(book.title, style: Theme.of(context).textTheme.titleLarge),
                      if (book.author.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(book.author, style: Theme.of(context).textTheme.bodyMedium),
                      ],
                      if (book.genre.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Chip(label: Text(book.genre), visualDensity: VisualDensity.compact),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Status', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final s in Status.values)
                  ChoiceChip(
                    label: Text(statusLabel(s)),
                    selected: book.status == s,
                    onSelected: (_) => ref.read(bookRepositoryProvider.notifier).updateStatus(book, s),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Rating', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            StarRating(
              score: book.rating,
              onChanged: (value) => ref.read(bookRepositoryProvider.notifier).updateRating(book, value),
            ),
            const SizedBox(height: 20),
            Text('Format', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final f in _formats)
                  ChoiceChip(
                    label: Text(f),
                    selected: book.format == f,
                    onSelected: (_) => ref
                        .read(bookRepositoryProvider.notifier)
                        .updateFormat(book, book.format == f ? null : f),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Series', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            TextField(
              controller: _seriesController,
              decoration: const InputDecoration(hintText: 'e.g. Dune, Book 1', border: OutlineInputBorder()),
              onChanged: (_) => setState(() => _seriesDirty = true),
            ),
            if (_seriesDirty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () {
                    ref.read(bookRepositoryProvider.notifier).updateSeries(
                      book,
                      _seriesController.text.trim().isEmpty ? null : _seriesController.text.trim(),
                    );
                    setState(() => _seriesDirty = false);
                    FocusScope.of(context).unfocus();
                  },
                  child: const Text('Save series'),
                ),
              ),
            ],
            const SizedBox(height: 20),
            Text('Review', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            TextField(
              controller: _reviewController,
              maxLines: 4,
              decoration: const InputDecoration(hintText: 'Notes, thoughts...', border: OutlineInputBorder()),
              onChanged: (_) => setState(() => _reviewDirty = true),
            ),
            if (_reviewDirty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () {
                    ref.read(bookRepositoryProvider.notifier).updateReview(
                      book,
                      _reviewController.text.trim().isEmpty ? null : _reviewController.text.trim(),
                    );
                    setState(() => _reviewDirty = false);
                    FocusScope.of(context).unfocus();
                  },
                  child: const Text('Save review'),
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (book.genre.isNotEmpty) ...[
              Text('Similar books', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              _buildShelfSimilar(context, book),
              _buildInternetSimilar(context, book),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => Share.share(buildBookShareText(book)),
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Share'),
                ),
                TextButton.icon(
                  onPressed: () => _confirmDelete(context, book),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  label: const Text('Delete', style: TextStyle(color: Colors.red)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShelfSimilar(BuildContext context, Book book) {
    final allBooks = ref.watch(bookRepositoryProvider).valueOrNull ?? [];
    final matches = similarInShelves(allBooks, book);

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        initiallyExpanded: _shelfExpanded,
        onExpansionChanged: (v) => setState(() => _shelfExpanded = v),
        title: Row(
          children: [
            const Icon(Icons.auto_stories_outlined, size: 18),
            const SizedBox(width: 8),
            Text('From your shelves', style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(width: 6),
            Text('${matches.length}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey)),
          ],
        ),
        children: matches.isEmpty
            ? [const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Nothing else in this genre yet.'))]
            : [
                for (final match in matches)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(match.title),
                    subtitle: match.author.isEmpty ? null : Text(match.author),
                    trailing: match.rating != null ? Icon(Icons.star, size: 16, color: Colors.amber.shade700) : null,
                    onTap: () => showBookDetail(context, match.id),
                  ),
              ],
      ),
    );
  }

  Widget _buildInternetSimilar(BuildContext context, Book book) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        initiallyExpanded: _internetExpanded,
        onExpansionChanged: (v) {
          setState(() {
            _internetExpanded = v;
            if (v) _discoverFuture ??= ref.read(bookRepositoryProvider.notifier).discoverByGenre(book.genre);
          });
        },
        title: Row(
          children: [
            const Icon(Icons.public, size: 18),
            const SizedBox(width: 8),
            Text('From the internet', style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
        children: [
          if (_discoverFuture != null)
            FutureBuilder<List<DiscoveredBook>>(
              future: _discoverFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final allBooks = ref.watch(bookRepositoryProvider).valueOrNull ?? [];
                final ownedTitles = allBooks.map((b) => b.title.trim().toLowerCase()).toSet();
                final results = (snapshot.data ?? [])
                    .where((d) => !ownedTitles.contains(d.title.trim().toLowerCase()))
                    .toList();
                if (results.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text("No new suggestions from Open Library for this genre right now."),
                  );
                }
                return Column(
                  children: [for (final discovered in results) _discoveredRow(context, book, discovered)],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _discoveredRow(BuildContext context, Book book, DiscoveredBook discovered) {
    final added = _justAdded.contains(discovered.title);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: discovered.coverUrl != null
            ? CachedNetworkImage(
                imageUrl: discovered.coverUrl!,
                width: 32,
                height: 48,
                fit: BoxFit.cover,
                placeholder: (_, _) => Container(width: 32, height: 48, color: Colors.grey.shade300),
                errorWidget: (_, _, _) => Container(width: 32, height: 48, color: Colors.grey.shade300),
              )
            : Container(width: 32, height: 48, color: Colors.grey.shade300),
      ),
      title: Text(discovered.title),
      subtitle: discovered.author.isEmpty ? null : Text(discovered.author),
      trailing: added
          ? const Icon(Icons.check, color: Colors.green)
          : IconButton(
              icon: const Icon(Icons.add_circle_outline),
              tooltip: 'Add to Want to Read',
              onPressed: () async {
                await ref
                    .read(bookRepositoryProvider.notifier)
                    .addBook(
                      title: discovered.title,
                      author: discovered.author,
                      status: Status.wantToRead,
                      genre: book.genre,
                    );
                if (mounted) setState(() => _justAdded.add(discovered.title));
              },
            ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Book book) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete book?'),
        content: Text('Delete "${book.title}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirm == true && mounted) {
      await ref.read(bookRepositoryProvider.notifier).deleteBook(book);
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}
