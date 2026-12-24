import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/responsive.dart';

void main() {
  group('homeGridColumns', () {
    test('竖屏固定 3 列', () {
      expect(homeGridColumns(360), 3);
      expect(homeGridColumns(599), 3);
    });

    test('手机横屏（约 790dp）为 4 列', () {
      expect(homeGridColumns(792), 4);
    });

    test('大屏按宽度增加，且不超过 7 列', () {
      expect(homeGridColumns(1000), 6);
      expect(homeGridColumns(2000), 7);
    });
  });

  group('listGridColumns', () {
    test('竖屏 1 列', () {
      expect(listGridColumns(400), 1);
      expect(listGridColumns(599), 1);
    });

    test('手机横屏 2 列', () {
      expect(listGridColumns(792), 2);
    });

    test('大屏最多 4 列', () {
      expect(listGridColumns(1000), 2);
      expect(listGridColumns(2000), 4);
    });
  });

  group('forumGridColumns', () {
    test('竖屏 1 列，横屏先 2 列', () {
      expect(forumGridColumns(400), 1);
      expect(forumGridColumns(792), 2);
    });

    test('大屏按宽度增加，但比首页稀疏', () {
      expect(forumGridColumns(1280), 3);
      expect(forumGridColumns(1600), 4);
      expect(forumGridColumns(2200), 4);
    });
  });

  test('宽屏断点为 840', () {
    expect(wideScreenBreakpoint, 840);
  });
}
