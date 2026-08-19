import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'data/app_settings.dart';
import 'data/book_repository.dart';
import 'data/selection.dart';
import 'features/bookshelf/add_book_screen.dart';
import 'features/bookshelf/bookshelf_screen.dart';
import 'features/last_synced_label.dart';
import 'features/recommendations.dart';
import 'features/settings/settings_screen.dart';
import 'models/book.dart';

Future<void> _showSurprise(BuildContext context, WidgetRef ref) async {
  final books = ref.read(bookRepositoryProvider).valueOrNull ?? [];
  final wantToRead = books.where((b) => b.status == Status.wantToRead).toList();
  if (wantToRead.isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Add some books to Want to Read first.')));
    return;
  }

  final genres = wantToRead.map((b) => b.genre).where((g) => g.isNotEmpty).toSet().toList()..sort();

  final selectedGenre = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Surprise me from...'),
      children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(context, ''), child: const Text('Any genre')),
        for (final g in genres) SimpleDialogOption(onPressed: () => Navigator.pop(context, g), child: Text(g)),
      ],
    ),
  );
  if (selectedGenre == null) return;

  final pick = surpriseBook(wantToRead, genre: selectedGenre.isEmpty ? null : selectedGenre);
  if (pick == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No books in that genre.')));
    }
    return;
  }
  if (context.mounted) showBookDetail(context, pick.id);
}

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    if (!settings.isConfigured) {
      return Scaffold(
        appBar: AppBar(title: const Text('Spine')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Point Spine at your spine-backend to get started.'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                  child: const Text('Open Settings'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final selectedIds = ref.watch(selectedBookIdsProvider);

    if (selectedIds.isNotEmpty) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Cancel selection',
            onPressed: () => ref.read(selectedBookIdsProvider.notifier).state = {},
          ),
          title: Text('${selectedIds.length} selected'),
          actions: [
            PopupMenuButton<Status>(
              icon: const Icon(Icons.drive_file_move_outline),
              tooltip: 'Move to...',
              itemBuilder: (context) => [
                for (final s in Status.values) PopupMenuItem(value: s, child: Text(statusLabel(s))),
              ],
              onSelected: (status) async {
                final books = ref.read(bookRepositoryProvider).valueOrNull ?? [];
                final selected = books.where((b) => selectedIds.contains(b.id));
                final notifier = ref.read(bookRepositoryProvider.notifier);
                for (final book in selected) {
                  await notifier.updateStatus(book, status);
                }
                ref.read(selectedBookIdsProvider.notifier).state = {};
              },
            ),
          ],
        ),
        body: const BookshelfScreen(),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [Text('Spine'), LastSyncedLabel()],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.casino_outlined),
            tooltip: 'Surprise me',
            onPressed: () => _showSurprise(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: const BookshelfScreen(),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AddBookScreen()),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}
