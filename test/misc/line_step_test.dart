import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/misc/line_step.dart';
import 'package:masiro/ui/screens/reader/chapter_content_scroll.dart';

void main() {
  group('stepScrollDelta', () {
    const lines = [
      LineBox(-90, -60),
      LineBox(-60, -30),
      LineBox(-30, 0),
      LineBox(0, 30),
      LineBox(30, 60),
      LineBox(60, 90),
      LineBox(90, 120),
    ];

    test('往后翻：被切到的那一行移到顶端', () {
      expect(stepScrollDelta(lines, 80, next: true), 60);
      expect(cutLineTop(lines, 80), 60);
    });

    test('往前翻：整行对齐且不漏行', () {
      expect(stepScrollDelta(lines, 80, next: false), -60);
    });

    test('没有更多内容时返回 null', () {
      const page = [LineBox(0, 30), LineBox(30, 60)];
      expect(stepScrollDelta(page, 80, next: true), isNull);
      expect(stepScrollDelta(page, 80, next: false), isNull);
      expect(cutLineTop(page, 80), isNull);
    });

    test('段落在屏幕下部才开始：整段留到下一屏', () {
      const lines = [
        LineBox(0, 30, blockTop: 0),
        LineBox(30, 60, blockTop: 0),
        LineBox(70, 100, blockTop: 70),
        LineBox(100, 130, blockTop: 70),
      ];
      expect(stepScrollDelta(lines, 110, next: true), 70);
      expect(cutLineTop(lines, 110), 70);
    });

    test('长段落按行断开，不留大片空白', () {
      const lines = [
        LineBox(0, 30, blockTop: 0),
        LineBox(30, 60, blockTop: 30),
        LineBox(60, 90, blockTop: 30),
        LineBox(90, 120, blockTop: 30),
      ];
      expect(stepScrollDelta(lines, 100, next: true), 90);
      expect(cutLineTop(lines, 100), 90);
    });

    test('往前翻优先落在段首', () {
      const lines = [
        LineBox(-120, -90, blockTop: -150),
        LineBox(-90, -60, blockTop: -150),
        LineBox(-60, -30, blockTop: -60),
        LineBox(-30, 0, blockTop: -60),
        LineBox(0, 30, blockTop: 0),
      ];
      expect(stepScrollDelta(lines, 100, next: false), -60);
    });

    test('章末留白过多时往回补满一屏', () {
      const lines = [
        LineBox(-90, -60),
        LineBox(-60, -30),
        LineBox(-30, 0),
        LineBox(0, 30),
      ];
      expect(fillLastScreenDelta(lines, 100), -60);
      expect(fillLastScreenDelta(lines, 30), isNull);
    });

    test('比一屏高的图片分几次看完', () {
      const image = [LineBox(0, 250, isText: false)];
      expect(stepScrollDelta(image, 100, next: true), 90);
      expect(cutLineTop(image, 100), isNull);
    });
  });

  testWidgets('无动画模式：滑动一次跳一屏，行不被切断，到头后请求切章', (
    tester,
  ) async {
    final content = ChapterContent(
      elements: [
        for (var i = 0; i < 30; i++) TextContent(text: '第$i段${'正文' * 60}'),
      ],
    );
    final boundaries = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: ChapterContentScroll(
            content: content,
            fontSize: 18,
            padding: const EdgeInsets.symmetric(vertical: 20),
            onStepBoundary: boundaries.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final finder = find.byType(ChapterContentScroll);
    final box = tester.renderObject<RenderBox>(finder);
    final height = box.size.height;

    double pixels() => tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;

    var steps = 0;
    double? previousCut;
    while (boundaries.isEmpty && steps < 40) {
      final lines = collectLineBoxes(box);
      previousCut = cutLineTop(lines, height);
      final before = pixels();
      await tester.drag(finder, const Offset(0, -80));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump();
      if (boundaries.isNotEmpty) {
        break;
      }
      final after = collectLineBoxes(box);
      expect(pixels(), greaterThan(before));
      if (previousCut != null && cutLineTop(after, height) != null) {
        // 顶端正好是一行的开头。
        expect(after.any((line) => line.top.abs() < 1), isTrue);
      }
      steps++;
    }
    expect(steps, greaterThan(3));
    expect(boundaries, [true]);
    expect(find.textContaining('第29段', findRichText: true), findsOneWidget);

    var back = 0;
    while (boundaries.length == 1 && back < 40) {
      await tester.drag(finder, const Offset(0, 80));
      await tester.pump();
      await tester.pump();
      back++;
    }
    expect(boundaries, [true, false]);
    expect(find.textContaining('第0段', findRichText: true), findsOneWidget);
  });

  Widget reader(
    ChapterContent content, {
    ReadPosition position = startPosition,
    ValueChanged<bool>? onStepBoundary,
  }) =>
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: ChapterContentScroll(
            content: content,
            fontSize: 18,
            position: position,
            onStepBoundary: onStepBoundary,
          ),
        ),
      );

  testWidgets('最后一次也翻到完整断点，不因内容不足一屏而只挪一小段', (tester) async {
    // 每段一行，断点就是第一行没显示完整的那一段。
    final content = ChapterContent(
      elements: [for (var i = 0; i < 40; i++) TextContent(text: '第$i段')],
    );
    final boundaries = <bool>[];
    await tester.pumpWidget(reader(content, onStepBoundary: boundaries.add));
    await tester.pumpAndSettle();
    final finder = find.byType(ChapterContentScroll);
    final box = tester.renderObject<RenderBox>(finder);
    var steps = 0;
    while (steps < 10) {
      final expected =
          stepScrollDelta(collectLineBoxes(box), box.size.height, next: true);
      final marker = find.textContaining('段', findRichText: true).last;
      final before = tester.getTopLeft(marker).dy;
      final text = tester.widget<RichText>(marker).text.toPlainText();
      await tester.drag(finder, const Offset(0, -80));
      await tester.pump();
      await tester.pump();
      if (boundaries.isNotEmpty) {
        break;
      }
      steps++;
      final after =
          tester.getTopLeft(find.text(text, findRichText: true).last).dy;
      expect(before - after, moreOrLessEquals(expected!, epsilon: 1));
    }
    expect(steps, greaterThan(0));
    expect(boundaries, [true]);
  });

  testWidgets('从后一章翻回来时停在补满的最后一屏', (tester) async {
    final content = ChapterContent(
      elements: [for (var i = 0; i < 40; i++) TextContent(text: '第$i段')],
    );
    await tester.pumpWidget(
      reader(
        content,
        position: const ReadPosition(elementIndex: 39, elementTopOffset: 0),
      ),
    );
    await tester.pumpAndSettle();
    final box =
        tester.renderObject<RenderBox>(find.byType(ChapterContentScroll));
    final last = tester.getBottomLeft(find.text('第39段', findRichText: true));
    expect(last.dy, greaterThan(box.size.height - 60));
    expect(last.dy, lessThanOrEqualTo(box.size.height + 1));
  });
}
