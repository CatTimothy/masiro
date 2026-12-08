import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/ui/screens/reader/chapter_paginator.dart';

const _style = TextStyle(fontSize: 16);

/// 把一页里的文字片段拼回去，用于校验内容没有丢、也没有重复。
String _flattenText(List<ReaderPage> pages, List<ChapterContentElement> elements) {
  final buffer = StringBuffer();
  for (final page in pages) {
    for (final fragment in page.fragments) {
      final element = elements[fragment.elementIndex];
      if (element is TextContent) {
        buffer.write(element.text.substring(fragment.start, fragment.end));
      }
    }
  }
  return buffer.toString();
}

void main() {
  test('分页结果覆盖全部文字，且不重复', () {
    final elements = <ChapterContentElement>[
      TextContent(text: '第一段。' * 40),
      TextContent(text: '第二段。' * 30),
      TextContent(text: '第三段。' * 20),
    ];

    final pages = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
    );

    expect(pages, isNotEmpty);
    final original = elements
        .whereType<TextContent>()
        .map((element) => element.text)
        .join();
    expect(_flattenText(pages, elements), original);
  });

  test('一页可以包含多个短段落（不会每段单独成页）', () {
    final elements = List<ChapterContentElement>.generate(
      10,
      (index) => TextContent(text: '第 $index 段。'),
    );

    final pages = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
    );

    expect(pages.length, lessThan(elements.length));
    expect(pages.first.fragments.length, greaterThan(1));
  });

  test('图片单独占一页', () {
    final elements = <ChapterContentElement>[
      TextContent(text: '前面一段文字'),
      ImageContent(src: 'https://example.com/a.jpg'),
      TextContent(text: '后面一段文字'),
    ];

    final pages = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
    );

    final imagePages =
        pages.where((page) => page.fragments.any((f) => f.isImage)).toList();
    expect(imagePages, hasLength(1));
    expect(imagePages.single.fragments, hasLength(1));
  });

  test('纯空白段落被跳过（与上下模式一致，不额外产生空行）', () {
    final elements = <ChapterContentElement>[
      TextContent(text: '第一段。'),
      TextContent(text: '\n\n\n'),
      TextContent(text: '   '),
      TextContent(text: '第二段。'),
    ];

    final pages = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
    );

    expect(_flattenText(pages, elements), '第一段。第二段。');
    expect(pages.single.fragments, hasLength(2));
  });

  test('标题块按标题字号参与分页（不丢字）', () {
    const headingText = '第二章 旅行的狼啊、胸怀大志吧';
    final elements = <ChapterContentElement>[
      HeadingContent(level: 1, text: headingText),
      TextContent(text: '正文。'),
    ];

    final pages = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
    );

    final headingFragments = pages
        .expand((page) => page.fragments)
        .where((fragment) => fragment.elementIndex == 0)
        .toList();
    expect(headingFragments, isNotEmpty);
    expect(headingFragments.first.start, 0);
    expect(headingFragments.last.end, headingText.length);
  });

  test('显示原文空白时纯空白段落参与分页', () {
    final elements = <ChapterContentElement>[
      TextContent(text: '第一段。'),
      TextContent(text: '　　'),
      TextContent(text: '第二段。'),
      TextContent(text: '　　'),
      TextContent(text: '第三段。'),
    ];

    final hidden = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 40,
    );
    final shown = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 40,
      includeBlankText: true,
    );

    expect(shown.length, greaterThan(hidden.length));
  });

  test('centerOn：锚点所在的页前后都有内容（锚点落在页面中间）', () {
    final elements = <ChapterContentElement>[
      for (var i = 0; i < 40; i++)
        TextContent(text: '第 $i 段，内容内容内容内容内容内容内容内容内容。'),
    ];

    final pages = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
      centerOn: (elementIndex: 20, charIndex: 0),
    );

    final original = elements.whereType<TextContent>().map((e) => e.text).join();
    expect(_flattenText(pages, elements), original);

    final pageIndex =
        pages.indexWhere((page) => page.fragments.any((f) => f.elementIndex == 20));
    expect(pageIndex, greaterThan(0));
    final page = pages[pageIndex];
    final fragmentIndex =
        page.fragments.indexWhere((f) => f.elementIndex == 20);
    expect(fragmentIndex, greaterThan(0));
    expect(page.fragments.length, greaterThan(fragmentIndex + 1));
  });

  test('centerOn 在章首时退化为普通分页', () {
    final elements = <ChapterContentElement>[
      for (var i = 0; i < 10; i++) TextContent(text: '第 $i 段。'),
    ];

    final plain = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
    );
    final centered = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
      centerOn: (elementIndex: 0, charIndex: 0),
    );

    expect(centered.length, plain.length);
  });

  test('尺寸非法时返回空页列表', () {
    final pages = paginateChapter(
      elements: [TextContent(text: '内容')],
      style: _style,
      width: 0,
      height: 0,
    );
    expect(pages, isEmpty);
  });
}
