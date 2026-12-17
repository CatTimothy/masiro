import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/reader_font.dart';

void main() {
  group('readerFontScaleFor', () {
    test('phone keeps the stored font size', () {
      expect(readerFontScaleFor(desktop: false, shortestSide: 390), 1.0);
    });

    test('tablet new 21 matches old 26', () {
      const scale = 26 / 21;
      expect(
        readerFontScaleFor(desktop: false, shortestSide: 800),
        closeTo(scale, 1e-9),
      );
      expect(21 * scale, closeTo(26, 1e-9));
    });

    test('desktop uses the normalized scale', () {
      expect(
        readerFontScaleFor(desktop: true, shortestSide: 400),
        closeTo(26 / 21, 1e-9),
      );
    });

    test('old non-phone sizes normalize without changing appearance', () {
      expect(normalizedReaderFontSize(26), 21);
      expect(normalizedReaderFontSize(14), 11);
      expect(normalizedReaderFontSize(12), 10);
      expect(normalizedReaderFontSize(32), 26);
    });
  });
}
