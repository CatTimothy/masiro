import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/ui/screens/reader/chapter_content_horizontal.dart';

/// 2x1 PNG：用于让图片页有明确的宽高比，验证留白区域不会被当成图片点击。
const _png2x1Base64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAIAAAB7QOjdAAAADUlEQVR4nGP4zwAE/wEHAAH/4iOeWQAAAABJRU5ErkJggg==';

void main() {
  testWidgets('左右翻页图片页只有实际图片区域触发图片查看', (tester) async {
    final directory = await Directory.systemTemp.createTemp('masiro-image-tap');
    addTearDown(() => directory.delete(recursive: true));
    final imageFile = File('${directory.path}/image.png');
    await imageFile.writeAsBytes(base64Decode(_png2x1Base64));

    var imageTaps = 0;
    var centerTaps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChapterContentHorizontal(
            content: ChapterContent(
              elements: <ChapterContentElement>[ImageContent(src: imageFile.path)],
            ),
            padding: EdgeInsets.zero,
            position: startPosition,
            direction: ReaderDirection.horizontalLtr,
            fontSize: 16,
            onPositionChange: (_) {},
            onBoundary: (_) {},
            onCenterTap: () => centerTaps++,
            onImageTap: (_) => imageTaps++,
          ),
        ),
      ),
    );
    await tester.pump();
    final imageContext = tester.element(
      find.byType(ChapterContentHorizontal),
    );
    await tester.runAsync(
      () => precacheImage(FileImage(imageFile), imageContext),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final box = tester.getRect(find.byType(ChapterContentHorizontal));
    // 图片是 2:1，在这个 800x600 的测试视口里实际绘制在中间约
    // 800x400 的区域；顶部留白点不应打开查看器。
    await tester.tapAt(Offset(box.center.dx, box.top + 20));
    await tester.pump();
    expect(imageTaps, 0);
    expect(centerTaps, 1);

    // 图片中间点仍应打开查看器，且不应同时触发 HUD 切换。
    await tester.tapAt(box.center);
    await tester.pump();
    expect(imageTaps, 1);
    expect(centerTaps, 1);
  });
}
