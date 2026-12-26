import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:masiro/misc/shortcut_icon.dart';

void main() {
  test('非正方形图片也能生成圆角快捷方式图标', () {
    final source = img.Image(width: 703, height: 1000);
    img.fill(source, color: img.ColorRgb8(30, 120, 200));
    final png = roundedShortcutIconPng(
      Uint8List.fromList(img.encodePng(source)),
    );
    expect(png, isNotNull);
    final decoded = img.decodePng(png!)!;
    expect(decoded.width, decoded.height);
    expect(decoded.getPixel(0, 0).a, 0);
  });

  test('透明头像会铺白色底，圆角外仍然透明', () {
    final source = img.Image(width: 100, height: 100, numChannels: 4);
    source.clear(img.ColorRgba8(0, 0, 0, 0));
    final png = roundedShortcutIconPng(
      Uint8List.fromList(img.encodePng(source)),
    );
    expect(png, isNotNull);
    final decoded = img.decodePng(png!)!;
    final center = decoded.getPixel(decoded.width ~/ 2, decoded.height ~/ 2);
    expect(center.a, 255);
    expect(center.r, 255);
    expect(center.g, 255);
    expect(center.b, 255);
    expect(decoded.getPixel(0, 0).a, 0);
  });
}
