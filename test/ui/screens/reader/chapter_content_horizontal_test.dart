import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/ui/screens/reader/chapter_content_horizontal.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => getIt.registerSingleton<Logger>(Logger(level: Level.off)));
  tearDownAll(getIt.reset);
  tearDown(() => readerPageTurnNotifier.value = ReaderPageTurn.none);

  late int current;
  late int total;
  late List<bool> boundaries;

  Future<void> pump(
    WidgetTester tester, {
    ReaderPageTurn pageTurn = ReaderPageTurn.none,
    ReaderDirection direction = ReaderDirection.horizontalLtr,
  }) async {
    current = 0;
    total = 0;
    boundaries = [];
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    final content = ChapterContent(
      elements: [TextContent(text: '正文内容' * 600)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChapterContentHorizontal(
            content: content,
            padding: const EdgeInsets.all(16),
            position: startPosition,
            direction: direction,
            fontSize: 20,
            pageTurn: pageTurn,
            onPositionChange: (_) {},
            onPageChanged: (page, count) {
              current = page;
              total = count;
            },
            canSwitchChapter: (_) => false,
            // 没有相邻章。
            onBoundary: (next) {
              boundaries.add(next);
              return false;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ChapterContentHorizontalState stateOf(WidgetTester tester) =>
      tester.state(find.byType(ChapterContentHorizontal));

  testWidgets('关闭长按图片后，已显示的图片页立即支持单击查看', (tester) async {
    final dir = Directory.systemTemp.createTempSync('masiro_image_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/test.png')
      ..writeAsBytesSync(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        ),
      );
    String? opened;
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    final content = ChapterContent(
      elements: [ImageContent(src: file.path)],
    );
    Future<void> pumpImage({required bool longPress}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChapterContentHorizontal(
              key: const ValueKey('image-page'),
              content: content,
              padding: const EdgeInsets.all(16),
              position: startPosition,
              direction: ReaderDirection.horizontalLtr,
              fontSize: 20,
              pageTurn: ReaderPageTurn.none,
              longPressImage: longPress,
              onImageLongPress: (url) => opened = url,
              onPositionChange: (_) {},
              onPageChanged: (_, __) {},
              canSwitchChapter: (_) => false,
              onBoundary: (_) => false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpImage(longPress: true);
    await pumpImage(longPress: false);
    await tester.tapAt(tester.getCenter(find.byType(ChapterContentHorizontal)));
    await tester.pump();

    expect(opened, file.path);
  });

  testWidgets('最后一章末尾再往后翻，仍能翻回上一页', (tester) async {
    await pump(tester);
    expect(total, greaterThan(2));
    while (boundaries.isEmpty) {
      stateOf(tester).turnPage(true);
      await tester.pumpAndSettle();
    }
    final last = current;
    stateOf(tester).turnPage(false);
    await tester.pumpAndSettle();
    expect(current, last - 1);
  });

  testWidgets('翻页动画选「无动画」时滑动直接换页', (tester) async {
    await pump(tester, pageTurn: ReaderPageTurn.instant);
    final first = current;
    await tester.drag(
      find.byType(ChapterContentHorizontal),
      const Offset(-120, 0),
    );
    // 只走一帧：没有任何过渡。
    await tester.pump();
    expect(current, first + 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.drag(
      find.byType(ChapterContentHorizontal),
      const Offset(120, 0),
    );
    await tester.pump();
    expect(current, first);
  });

  testWidgets('在无动画与覆盖动画之间切换不会出现控制器异常', (tester) async {
    await pump(tester, pageTurn: ReaderPageTurn.instant);
    readerPageTurnNotifier.value = ReaderPageTurn.cover;
    await tester.pump();
    expect(tester.takeException(), isNull);

    readerPageTurnNotifier.value = ReaderPageTurn.instant;
    await tester.pump();
    expect(tester.takeException(), isNull);

    readerPageTurnNotifier.value = ReaderPageTurn.cover;
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('从右往左翻时滑动方向相反', (tester) async {
    await pump(
      tester,
      pageTurn: ReaderPageTurn.instant,
      direction: ReaderDirection.horizontalRtl,
    );
    final first = current;
    await tester.drag(
      find.byType(ChapterContentHorizontal),
      const Offset(120, 0),
    );
    await tester.pump();
    expect(current, first + 1);
  });
}
