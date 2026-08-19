import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Book ids currently selected for a bulk status change. Lives outside
/// BookshelfScreen's own state so HomeShell's AppBar (a sibling, not a
/// parent) can show contextual "N selected" actions without threading
/// callbacks through the widget tree.
final selectedBookIdsProvider = StateProvider<Set<String>>((ref) => {});
