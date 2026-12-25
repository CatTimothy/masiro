import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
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
}
