import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/ui/screens/reader/chapter_content_scroll.dart';

/// 取 Text 的纯文字（Text.rich 的 data 为 null，需要从 textSpan 取）。
String? _plainText(Text text) => text.data ?? text.textSpan?.toPlainText();

void main() {
  testWidgets('上下模式不渲染纯空白段落（否则两段之间会多出一大段空行）', (
    tester,
  ) async {
    final content = ChapterContent(
      elements: <ChapterContentElement>[
        TextContent(text: '第一段。'),
        TextContent(text: '\n\n\n'),
        TextContent(text: '第二段。'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChapterContentScroll(content: content, fontSize: 16),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('第一段。'), findsOneWidget);
    expect(find.text('第二段。'), findsOneWidget);
    final blankTexts = tester.widgetList<Text>(find.byType(Text)).where(
          (text) => _plainText(text)?.trim().isEmpty ?? false,
        );
    expect(blankTexts, isEmpty);
  });

  testWidgets('打开「显示原文空白」后空行照常渲染（与左右模式一致）', (tester) async {
    final content = ChapterContent(
      elements: <ChapterContentElement>[
        TextContent(text: '第一段。'),
        TextContent(text: '　　'),
        TextContent(text: '第二段。'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChapterContentScroll(
            content: content,
            fontSize: 16,
            showOriginalBlank: true,
          ),
        ),
      ),
    );
    await tester.pump();

    final blankTexts = tester.widgetList<Text>(find.byType(Text)).where(
          (text) => _plainText(text)?.trim().isEmpty ?? false,
        );
    expect(blankTexts, isNotEmpty);
  });

  testWidgets('上下模式修改字号后正文立即使用新字号', (tester) async {
    final content = ChapterContent(
      elements: <ChapterContentElement>[TextContent(text: '第一段。')],
    );
    Widget build(int size) => MaterialApp(
          home: Scaffold(
            body: ChapterContentScroll(content: content, fontSize: size),
          ),
        );

    Set<double?> sizeOf() {
      final rich =
          tester.widgetList<RichText>(find.byType(RichText)).firstWhere(
                (text) => text.text.toPlainText().contains('第一段'),
              );
      final sizes = <double?>{};
      rich.text.visitChildren((span) {
        if (span != rich.text) {
          sizes.add(span.style?.fontSize);
        }
        return true;
      });
      return sizes;
    }

    await tester.pumpWidget(build(16));
    await tester.pump();
    final before = sizeOf();
    await tester.pumpWidget(build(30));
    await tester.pump();
    final after = sizeOf();
    expect(after, isNot(before));
  });

  testWidgets('上下模式滚动后改字号/行高，视口顶端的内容不跳走', (tester) async {
    final content = ChapterContent(
      elements: <ChapterContentElement>[
        for (var i = 0; i < 80; i++) TextContent(text: '第$i段。${'内容' * 80}'),
      ],
    );
    Widget build(int size, double lineHeight) => MaterialApp(
          home: Scaffold(
            body: ChapterContentScroll(
              content: content,
              fontSize: size,
              lineHeight: lineHeight,
            ),
          ),
        );
    // 视口顶端所在的段落。
    String topParagraph() {
      String? top;
      var best = double.negativeInfinity;
      for (final element in find.byType(RichText).evaluate()) {
        final box = element.renderObject! as RenderBox;
        final dy = box.localToGlobal(Offset.zero).dy;
        final text = (element.widget as RichText).text.toPlainText();
        if (dy <= 1 && dy > best && text.startsWith('第')) {
          best = dy;
          top = text.substring(0, text.indexOf('。'));
        }
      }
      return top!;
    }

    await tester.pumpWidget(build(16, 1.4));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ChapterContentScroll),
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();
    final before = topParagraph();
    expect(before, isNot('第0段'));

    for (final (size, lineHeight) in [(20, 1.4), (28, 1.4), (28, 2.2)]) {
      await tester.pumpWidget(build(size, lineHeight));
      await tester.pumpAndSettle();
      expect(topParagraph(), before);
    }
  });

  testWidgets('卷名页占满一屏并居中，正文从下一屏开始', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChapterContentScroll(
            content: applyVolumeTitlePage(
              ChapterContent(
                elements: [
                  HeadingContent(level: 1, text: '第一卷'),
                  HeadingContent(level: 2, text: '第一话'),
                  TextContent(text: '正文。'),
                ],
              ),
            ),
            fontSize: 16,
          ),
        ),
      ),
    );
    await tester.pump();
    final screen = tester.getSize(find.byType(ChapterContentScroll));
    final title = tester.getCenter(find.text('第一卷'));
    expect(title.dx, moreOrLessEquals(screen.width / 2, epsilon: 1));
    expect(title.dy, moreOrLessEquals(screen.height / 2, epsilon: 30));
    expect(
      tester
          .getTopLeft(find.text('第一话', skipOffstage: false))
          .dy,
      greaterThanOrEqualTo(screen.height),
    );
  });
}
