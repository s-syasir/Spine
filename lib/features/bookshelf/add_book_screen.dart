import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/book_repository.dart';
import '../../models/book.dart';
import 'barcode_scan_screen.dart';

class AddBookScreen extends ConsumerStatefulWidget {
  const AddBookScreen({super.key});

  @override
  ConsumerState<AddBookScreen> createState() => _AddBookScreenState();
}

class _AddBookScreenState extends ConsumerState<AddBookScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _author = TextEditingController();
  Status _status = Status.wantToRead;
  List<String> _allGenres = [];
  bool _saving = false;
  bool _scanning = false;
  // The exact scanned edition's cover/page count - cleared if the title or
  // author is hand-edited afterward, since at that point it's no longer
  // necessarily the same book.
  String? _scannedCoverUrl;
  int? _scannedPageCount;

  @override
  void initState() {
    super.initState();
    ref.read(bookRepositoryProvider.notifier).getAllGenres().then((genres) {
      if (mounted) setState(() => _allGenres = genres);
    });
    _title.addListener(_clearScannedCoverIfEdited);
    _author.addListener(_clearScannedCoverIfEdited);
  }

  void _clearScannedCoverIfEdited() {
    if (_scannedCoverUrl == null) return;
    setState(() {
      _scannedCoverUrl = null;
      _scannedPageCount = null;
    });
  }

  @override
  void dispose() {
    _title.removeListener(_clearScannedCoverIfEdited);
    _author.removeListener(_clearScannedCoverIfEdited);
    _title.dispose();
    _author.dispose();
    super.dispose();
  }

  Future<void> _scanBarcode() async {
    final isbn = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScanScreen()),
    );
    if (isbn == null || !mounted) return;

    setState(() => _scanning = true);
    try {
      final result = await ref.read(bookRepositoryProvider.notifier).lookupByIsbn(isbn);
      if (!mounted) return;
      if (result == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('No book found for that barcode')));
        return;
      }
      _title.text = result.title;
      _author.text = result.author;
      // Set after the text fields, since assigning .text above fires the
      // clear-on-edit listener - this is the real value, not an edit.
      setState(() {
        _scannedCoverUrl = result.coverUrl;
        _scannedPageCount = result.pageCount;
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lookup failed: $e')));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _save(String genre) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await ref.read(bookRepositoryProvider.notifier).addBook(
      title: _title.text.trim(),
      author: _author.text.trim(),
      status: _status,
      genre: genre,
      coverUrl: _scannedCoverUrl,
      pageCount: _scannedPageCount,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    String genre = '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add book'),
        actions: [
          IconButton(
            icon: _scanning
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan barcode',
            onPressed: _scanning ? null : _scanBarcode,
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _author,
              decoration: const InputDecoration(labelText: 'Author'),
            ),
            const SizedBox(height: 12),
            Autocomplete<String>(
              optionsBuilder: (value) {
                if (value.text.trim().isEmpty) return _allGenres;
                return _allGenres.where((g) => g.toLowerCase().contains(value.text.trim().toLowerCase()));
              },
              onSelected: (selection) => genre = selection,
              fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
                return TextFormField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: (value) => genre = value,
                  decoration: const InputDecoration(
                    labelText: 'Genre',
                    hintText: 'e.g. Classic Literature, Sci-Fi, Fantasy',
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Text('Status', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final s in Status.values)
                  ChoiceChip(
                    label: Text(statusLabel(s)),
                    selected: _status == s,
                    onSelected: (_) => setState(() => _status = s),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : () => _save(genre),
              child: _saving
                  ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
