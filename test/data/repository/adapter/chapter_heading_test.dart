import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/adapter/chapter_detail_response_adapter.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';

void main() {
  test('正文首行的「卷名篇.小节」拆成两行标题，重复首行被去掉', () {
    final elements = applyChapterHeading(
      elements: <ChapterContentElement>[
        TextContent(text: '　　旅行的狼啊、胸怀大志吧篇.7◆稀有道具重于性命'),
        TextContent(text: '　　但死瞄着脖子攻击，并打出会心。'),
      ],
      chapterTitle: '7◆稀有道具重于性命',
      volumeTitle: '第二章 旅行的狼啊、胸怀大志吧',
    );

    expect(elements, hasLength(3));
    final heading = elements[0] as HeadingContent;
    expect(heading.level, 1);
    expect(heading.text, '第二章 旅行的狼啊、胸怀大志吧');
    final section = elements[1] as HeadingContent;
    expect(section.level, 2);
    expect(section.text, '7◆稀有道具重于性命');
    expect((elements[2] as TextContent).text, '　　但死瞄着脖子攻击，并打出会心。');
  });

  test('标题后面紧跟的空行被去掉（标题与正文之间固定一行间距）', () {
    final elements = applyChapterHeading(
      elements: <ChapterContentElement>[
        TextContent(text: '　　旅行的狼啊、胸怀大志吧篇.7◆稀有道具重于性命'),
        TextContent(text: '　　'),
        TextContent(text: '　　正文第一段。'),
      ],
      chapterTitle: '7◆稀有道具重于性命',
      volumeTitle: '第二章 旅行的狼啊、胸怀大志吧',
    );

    expect(elements, hasLength(3));
    expect(elements[2], isA<TextContent>());
    expect((elements[2] as TextContent).text, '　　正文第一段。');
  });

  test('首行不是重复标题时正文保持原样', () {
    final elements = applyChapterHeading(
      elements: <ChapterContentElement>[
        TextContent(text: '　　正文第一段。'),
        TextContent(text: '　　正文第二段。'),
      ],
      chapterTitle: '7◆稀有道具重于性命',
      volumeTitle: '第二章 旅行的狼啊、胸怀大志吧',
    );

    expect(elements, hasLength(4));
    expect((elements[2] as TextContent).text, '　　正文第一段。');
    expect((elements[3] as TextContent).text, '　　正文第二段。');
  });

  test('没有卷信息时只生成小节标题（不显示作品名）', () {
    final elements = applyChapterHeading(
      elements: <ChapterContentElement>[TextContent(text: '　　正文。')],
      chapterTitle: '7◆稀有道具重于性命',
    );

    expect(elements, hasLength(2));
    expect(elements.first, isA<HeadingContent>());
    expect((elements.first as HeadingContent).level, 2);
    expect((elements.last as TextContent).text, '　　正文。');
  });
}
