import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/ui/screens/reader/chapter_content_scroll.dart';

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
          (text) => text.data != null && text.data!.trim().isEmpty,
        );
    expect(blankTexts, isEmpty);
  });
}
