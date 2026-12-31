import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/ui/screens/reader/chapter_content_horizontal.dart';
import 'package:masiro/ui/screens/reader/reader_image_gesture.dart';
import 'package:masiro/ui/screens/reader/ruby_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => getIt.registerSingleton<Logger>(Logger(level: Level.off)));
  tearDownAll(getIt.reset);
  tearDown(() {
    readerPageTurnNotifier.value = ReaderPageTurn.none;
    readerLongPressImageNotifier.value = true;
  });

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

  testWidgets('切换开关后，已显示的图片页手势立即更新', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    final content = ChapterContent(
      elements: [ImageContent(src: '/tmp/masiro-placeholder.png')],
    );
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
            onImageLongPress: (_) {},
            onPositionChange: (_) {},
            onPageChanged: (_, __) {},
            canSwitchChapter: (_) => false,
            onBoundary: (_) => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    GestureDetector imageGesture() => tester.widget<GestureDetector>(
      find.descendant(
        of: find.byType(ReaderImageGesture),
        matching: find.byType(GestureDetector),
      ),
    );

    expect(find.byType(ReaderImageGesture), findsOneWidget);
    expect(imageGesture().onTap, isNull);
    expect(imageGesture().onLongPress, isNotNull);

    readerLongPressImageNotifier.value = false;
    await tester.pump();

    expect(imageGesture().onTap, isNotNull);
    expect(imageGesture().onLongPress, isNull);
  });

  testWidgets('停下后先排好前后页，翻页时直接使用', (tester) async {
    await pump(tester);
    final all = find.byType(LinkedRubyText, skipOffstage: false);
    expect(all, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(all, findsNWidgets(2));
    final next = tester.stateList(all).last;
    stateOf(tester).turnPage(true);
    await tester.pumpAndSettle();
    expect(current, 1);
    expect(tester.state(find.byType(LinkedRubyText)), same(next));
  });

  testWidgets('全选只选到看得见的这一页', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    String? selected;
    final region = GlobalKey<SelectionAreaState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SelectionArea(
            key: region,
            onSelectionChanged: (value) => selected = value?.plainText,
            child: ChapterContentHorizontal(
              content: ChapterContent(
                elements: [
                  for (var i = 0; i < 200; i++) TextContent(text: '<$i>'),
                ],
              ),
              padding: const EdgeInsets.all(16),
              position: startPosition,
              direction: ReaderDirection.horizontalLtr,
              fontSize: 20,
              onPositionChange: (_) {},
              onPageChanged: (_, __) {},
              canSwitchChapter: (_) => false,
              onBoundary: (_) => false,
            ),
          ),
        ),
      ),
    );
    Future<String> selectAll() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      region.currentState!.selectableRegion.selectAll();
      await tester.pump();
      return selected!;
    }

    final first = await selectAll();
    expect(first, startsWith('<0>'));
    tester
        .state<ChapterContentHorizontalState>(
          find.byType(ChapterContentHorizontal),
        )
        .turnPage(true);
    await tester.pumpAndSettle();
    final second = await selectAll();
    expect(second, isNot(contains('<0>')));
    expect(second.length, lessThan(first.length * 2));
    expect(tester.takeException(), isNull);
  });

  for (final mode in [
    ReaderPageTurn.cover,
    ReaderPageTurn.coverFade,
    ReaderPageTurn.curl,
    ReaderPageTurn.translate,
  ]) {
    testWidgets('${mode.name}：翻页开始时旧页正文不重建', (tester) async {
      readerPageTurnNotifier.value = mode;
      await pump(tester, pageTurn: mode);
      final before = tester.state(find.byType(LinkedRubyText).first);
      stateOf(tester).turnPage(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester.stateList(find.byType(LinkedRubyText)),
        contains(same(before)),
      );
      await tester.pumpAndSettle();
      expect(current, 1);
    });
  }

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

  for (final (direction, nextSide) in [
    (ReaderDirection.horizontalLtr, 0.9),
    (ReaderDirection.horizontalRtl, 0.1),
  ]) {
    testWidgets('${direction.name}：点击翻页区与阅读方向一致', (tester) async {
      await pump(
        tester,
        pageTurn: ReaderPageTurn.instant,
        direction: direction,
      );
      final rect = tester.getRect(find.byType(ChapterContentHorizontal));
      Future<void> tapAt(double ratio) async {
        await tester.tapAt(
          Offset(rect.left + rect.width * ratio, rect.center.dy),
        );
        await tester.pumpAndSettle();
      }

      await tapAt(nextSide);
      expect(current, 1);
      await tapAt(0.5);
      expect(current, 1);
      await tapAt(1 - nextSide);
      expect(current, 0);
      // 取消文字选区后的点击走同一套规则。
      stateOf(tester).tapAfterDismiss(Offset(rect.width * nextSide, 100));
      await tester.pumpAndSettle();
      expect(current, 1);
    });
  }

  /// 逐页检查正文的上下边界。
  Future<void> expectPagesFit(
    WidgetTester tester, {
    required double fontScale,
    required double margin,
    bool vertical = false,
    ReaderDirection direction = ReaderDirection.horizontalLtr,
  }) async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final elements = <ChapterContentElement>[
      for (var i = 0; i < 12; i++) ...[
        HeadingContent(level: 1, text: '第$i节 ${'很长的标题' * 6}'),
        TextContent(text: '　　${'正文内容，包含标点。' * (9 + i * 3)}'),
        TextContent(text: 'Mixed latin words 123 与中文' * (i + 1)),
      ],
    ];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(400, 700),
            textScaler: TextScaler.linear(fontScale),
          ),
          child: Scaffold(
            body: ChapterContentHorizontal(
              content: ChapterContent(elements: elements),
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: margin),
              position: startPosition,
              direction: direction,
              fontSize: 20,
              pageTurn: ReaderPageTurn.instant,
              verticalWriting: vertical,
              onPositionChange: (_) {},
              onPageChanged: (page, count) {
                current = page;
                total = count;
              },
              canSwitchChapter: (_) => false,
              onBoundary: (_) => false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(total, greaterThan(3));
    final tops = <double>{};
    for (var page = 0; page < total; page++) {
      // 溢出时 Column 会抛 RenderFlex overflowed。
      expect(tester.takeException(), isNull, reason: '第 $page 页');
      final texts = find.byType(RichText).hitTestable();
      var top = double.infinity;
      for (final element in texts.evaluate()) {
        final box = element.renderObject! as RenderBox;
        final rect = MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
        top = math.min(top, rect.top);
        expect(
          rect.bottom,
          lessThanOrEqualTo(700 - margin + 1),
          reason: '第 $page 页超出下边界',
        );
        expect(rect.left, greaterThanOrEqualTo(19), reason: '第 $page 页');
        expect(rect.right, lessThanOrEqualTo(381), reason: '第 $page 页');
      }
      tops.add(top.roundToDouble());
      stateOf(tester).turnPage(true);
      await tester.pumpAndSettle();
    }
    // 每一页（不只第一页）都从同一个上边距开始。
    expect(tops, hasLength(1));
    expect(tops.single, greaterThanOrEqualTo(margin));
  }

  for (final scale in [1.0, 1.3, 1.7]) {
    testWidgets('每页文字都不超出页面（系统字体 $scale 倍）', (tester) async {
      await expectPagesFit(tester, fontScale: scale, margin: 12);
    });
  }

  testWidgets('上下留白对每一页生效', (tester) async {
    await expectPagesFit(tester, fontScale: 1, margin: 80);
  });

  for (final direction in [
    ReaderDirection.horizontalLtr,
    ReaderDirection.horizontalRtl,
  ]) {
    testWidgets('直排 ${direction.name}：直行顺序跟随阅读方向', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesRepository.init();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChapterContentHorizontal(
              content: ChapterContent(
                elements: [TextContent(text: '第一段'), TextContent(text: '第二段')],
              ),
              padding: const EdgeInsets.all(16),
              position: startPosition,
              direction: direction,
              fontSize: 20,
              verticalWriting: true,
              onPositionChange: (_) {},
              onPageChanged: (_, __) {},
              canSwitchChapter: (_) => false,
              onBoundary: (_) => false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final first = tester.getCenter(find.text('第一段', findRichText: true)).dx;
      final second = tester.getCenter(find.text('第二段', findRichText: true)).dx;
      expect(first > second, direction.isRightToLeft);
    });
  }

  for (final direction in [
    ReaderDirection.horizontalLtr,
    ReaderDirection.horizontalRtl,
  ]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('直排 ${direction.name}：每页都在边距内（系统字体 $scale 倍）',
          (tester) async {
        await expectPagesFit(
          tester,
          fontScale: scale,
          margin: 30,
          vertical: true,
          direction: direction,
        );
      });
    }
  }

  for (final vertical in [false, true]) {
    testWidgets('卷名页单独一页且居中（直排：$vertical）', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesRepository.init();
      var pages = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChapterContentHorizontal(
              content: applyVolumeTitlePage(
                ChapterContent(
                  elements: [
                    HeadingContent(level: 1, text: '第一卷'),
                    HeadingContent(level: 2, text: '第一话'),
                    TextContent(text: '正文。'),
                  ],
                ),
              ),
              padding: const EdgeInsets.all(16),
              position: startPosition,
              direction: ReaderDirection.horizontalRtl,
              verticalWriting: vertical,
              fontSize: 20,
              onPositionChange: (_) {},
              onPageChanged: (_, count) => pages = count,
              onBoundary: (_) => false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(pages, 2);
      final screen = tester.getSize(find.byType(ChapterContentHorizontal));
      final title =
          tester.getCenter(find.text('第一卷', findRichText: true).first);
      expect(title.dx, moreOrLessEquals(screen.width / 2, epsilon: 30));
      expect(title.dy, moreOrLessEquals(screen.height / 2, epsilon: 30));
    });
  }
}
