import 'package:flutter/material.dart';
import '../../models/book.dart';

const double shelfSpineHeight = 130;
const double _minSpineWidth = 18;
const double _maxSpineWidth = 52;
const double _defaultSpineWidth = 26;

/// Wider spine for a thicker book - Open Library's median page count drives
/// this when known, otherwise every book gets the same default width.
double spineWidthFor(int? pageCount) {
  if (pageCount == null || pageCount <= 0) return _defaultSpineWidth;
  final clamped = pageCount.clamp(80, 1000);
  final t = (clamped - 80) / (1000 - 80);
  return _minSpineWidth + t * (_maxSpineWidth - _minSpineWidth);
}

Color? parseSpineColor(String? hex) {
  if (hex == null || hex.length != 7 || !hex.startsWith('#')) return null;
  final value = int.tryParse(hex.substring(1), radix: 16);
  if (value == null) return null;
  return Color(0xFF000000 | value);
}

/// A deterministic fallback color (by genre) for books whose cover art
/// hasn't been sampled yet, or was never found - keeps the shelf looking
/// intentional rather than a wall of identical gray bars while loading.
Color fallbackSpineColor(String genre) {
  const palette = [
    Color(0xFF6B4226),
    Color(0xFF3E5C50),
    Color(0xFF4A3B6B),
    Color(0xFF7A3B3B),
    Color(0xFF2F4858),
    Color(0xFF6B5B3E),
    Color(0xFF3B5C6B),
    Color(0xFF5C3B4E),
  ];
  return palette[genre.hashCode.abs() % palette.length];
}

/// A single book rendered as a narrow vertical spine - the shelf's atomic
/// unit. Real spine photography doesn't exist as free data anywhere, so
/// this is a synthesized stand-in: a colored bar (sampled from the real
/// front-cover art when available) with the title running vertically, the
/// same visual language real bookshelf apps without licensed cover-photo
/// spines use.
class SpineWidget extends StatelessWidget {
  final Book book;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selected;

  const SpineWidget({
    super.key,
    required this.book,
    required this.onTap,
    this.onLongPress,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = parseSpineColor(book.spineColor) ?? fallbackSpineColor(book.genre);
    final width = spineWidthFor(book.pageCount);
    final textColor = ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white.withValues(alpha: 0.92)
        : Colors.black.withValues(alpha: 0.85);

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        width: width,
        height: shelfSpineHeight,
        margin: const EdgeInsets.symmetric(horizontal: 0.5),
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.horizontal(right: Radius.circular(2)),
          border: selected ? Border.all(color: Colors.white, width: 3) : null,
          boxShadow: [
            if (selected)
              const BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 0))
            else
              const BoxShadow(color: Colors.black26, blurRadius: 1, offset: Offset(1, 0)),
          ],
        ),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            RotatedBox(
              quarterTurns: 3,
              child: Center(
                child: Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
            if (selected)
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.check_circle, color: Colors.white, size: 16),
              ),
          ],
        ),
      ),
    );
  }
}
