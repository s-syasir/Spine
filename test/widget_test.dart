import 'package:flutter_test/flutter_test.dart';
import 'package:spine/features/bookshelf/spine_widget.dart';

void main() {
  test('spineWidthFor is monotonic and clamps at both ends', () {
    expect(spineWidthFor(null), 26);
    expect(spineWidthFor(0), 26);
    expect(spineWidthFor(80), lessThan(spineWidthFor(500)));
    expect(spineWidthFor(500), lessThan(spineWidthFor(1000)));
    expect(spineWidthFor(80), spineWidthFor(1));
    expect(spineWidthFor(1000), spineWidthFor(5000));
  });

  test('parseSpineColor accepts a well-formed hex string, rejects everything else', () {
    expect(parseSpineColor('#3a2a1e'), isNotNull);
    expect(parseSpineColor(null), isNull);
    expect(parseSpineColor(''), isNull);
    expect(parseSpineColor('not-a-color'), isNull);
    expect(parseSpineColor('3a2a1e'), isNull); // missing '#'
  });

  test('fallbackSpineColor is deterministic for the same genre', () {
    expect(fallbackSpineColor('Sci-Fi'), fallbackSpineColor('Sci-Fi'));
  });
}
