import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/ui/screens/reader/chapter_content_scroll.dart';
import 'package:masiro/ui/screens/reader/line_step_scroll.dart';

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

    var steps = 0;
    double? previousCut;
    while (boundaries.isEmpty && steps < 40) {
      final lines = collectLineBoxes(box);
      previousCut = cutLineTop(lines, height);
      final before = lines.map((line) => line.top).toList();
      await tester.drag(finder, const Offset(0, -80));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump();
      if (boundaries.isNotEmpty) {
        break;
      }
      final after = collectLineBoxes(box);
      expect(after.map((line) => line.top).toList(), isNot(before));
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
}
