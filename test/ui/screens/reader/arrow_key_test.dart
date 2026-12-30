import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';

void main() {
  bool? next(LogicalKeyboardKey key, {required bool rtl}) =>
      arrowKeyTurnsNext(key, rightToLeft: rtl);

  test('从左往右：左键上一页，右键下一页', () {
    expect(next(LogicalKeyboardKey.arrowLeft, rtl: false), isFalse);
    expect(next(LogicalKeyboardKey.arrowRight, rtl: false), isTrue);
  });

  test('从右往左：左键下一页，右键上一页', () {
    expect(next(LogicalKeyboardKey.arrowLeft, rtl: true), isTrue);
    expect(next(LogicalKeyboardKey.arrowRight, rtl: true), isFalse);
  });

  test('上下键不受方向影响，其它按键不处理', () {
    for (final rtl in [false, true]) {
      expect(next(LogicalKeyboardKey.arrowUp, rtl: rtl), isFalse);
      expect(next(LogicalKeyboardKey.arrowDown, rtl: rtl), isTrue);
      expect(next(LogicalKeyboardKey.space, rtl: rtl), isNull);
    }
  });
}
