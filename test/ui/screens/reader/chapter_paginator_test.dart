import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/misc/chapter.dart';
import 'package:masiro/misc/render.dart';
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

  test('tailReserve：最后一页留出空白，放不下时移走末尾几行，文字不丢', () {
    for (var length = 1; length < 60; length++) {
      final elements = <ChapterContentElement>[
        HeadingContent(level: 1, text: '标题'),
        TextContent(text: '一二三四五六七八九十。' * length),
      ];
      final pages = paginateChapter(
        elements: elements,
        style: _style,
        width: 320,
        height: 480,
        tailReserve: 200,
      );
      expect(pages.last.used, greaterThan(0));
      expect(pages.last.used + 200, lessThanOrEqualTo(480));
      expect(_flattenText(pages, elements), '一二三四五六七八九十。' * length);
    }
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

  test('显示原文空白时，图片旁边的空白不单独成页', () {
    final elements = <ChapterContentElement>[
      TextContent(text: '前文。'),
      ImageContent(src: 'https://example.com/a.jpg'),
      TextContent(text: '　　'),
      ImageContent(src: 'https://example.com/b.jpg'),
      TextContent(text: '　　'),
      TextContent(text: '　　'),
      TextContent(text: '后文。'),
    ];

    final pages = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
      includeBlankText: true,
    );

    final imagePageIndices = <int>[];
    for (var i = 0; i < pages.length; i++) {
      if (pages[i].fragments.any((fragment) => fragment.isImage)) {
        imagePageIndices.add(i);
      }
    }
    expect(imagePageIndices, hasLength(2));
    expect(
      imagePageIndices[1] - imagePageIndices[0],
      1,
      reason: '两张图片应连续翻页，中间不能夹着只含空白的页',
    );

    for (final page in pages) {
      final onlyBlankText = page.fragments.every((fragment) {
        final element = elements[fragment.elementIndex];
        return element is TextContent && isBlankTextElement(element);
      });
      expect(onlyBlankText, isFalse);
    }

    // 三处空白元素（下标 2、4、5）都紧邻图片，应该被跳过。
    final blankFragments = pages
        .expand((page) => page.fragments)
        .where((fragment) => const [2, 4, 5].contains(fragment.elementIndex))
        .toList();
    expect(blankFragments, isEmpty);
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

  test('alignToStart：新页第一行从锚点字符开始（横竖屏页首不变）', () {
    final elements = <ChapterContentElement>[
      for (var i = 0; i < 40; i++)
        TextContent(text: '第 $i 段，内容内容内容内容内容内容内容内容内容。'),
    ];

    final pages = paginateChapter(
      elements: elements,
      style: _style,
      width: 320,
      height: 480,
      centerOn: (elementIndex: 20, charIndex: 5),
      alignToStart: true,
    );

    final pageIndex = pages.indexWhere(
      (page) => page.fragments.any(
        (f) => f.elementIndex == 20 && f.start <= 5 && f.end > 5,
      ),
    );
    expect(pageIndex, greaterThanOrEqualTo(0));
    final page = pages[pageIndex];
    expect(page.fragments.first.elementIndex, 20);
    expect(page.fragments.first.start, 5);
  });

  test('注音不会被分页切开（跨行的注音整段留在同一页）', () {
    final text = '${'前文' * 40}${'被注音的文字' * 8}${'后文' * 40}';
    const note = RubyNote(
      start: 80,
      end: 80 + 6 * 8,
      note: 'Annotation',
    );
    final elements = <ChapterContentElement>[
      TextContent(text: text, notes: const [note]),
    ];

    final pages = paginateChapter(
      elements: elements,
      style: _style,
      width: 200,
      height: 60,
    );

    expect(_flattenText(pages, elements), text);
    var fullNotePages = 0;
    for (final page in pages) {
      for (final fragment in page.fragments) {
        final overlaps = fragment.start < note.end && fragment.end > note.start;
        if (!overlaps) {
          continue;
        }
        // 要么完整包含注音，要么完全不相交
        expect(fragment.start <= note.start, isTrue);
        expect(fragment.end >= note.end, isTrue);
        fullNotePages++;
      }
    }
    expect(fullNotePages, greaterThan(0));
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

  test('卷名页单独占一页，元素下标不变', () {
    final content = ChapterContent(
      elements: [
        HeadingContent(level: 1, text: '第一卷'),
        HeadingContent(level: 2, text: '第一话'),
        TextContent(text: '正文。'),
      ],
    );
    List<List<int>> pagesOf(ChapterContent content, {int? centerOn}) => [
          for (final page in paginateChapter(
            elements: content.elements,
            style: _style,
            width: 320,
            height: 480,
            centerOn: centerOn == null
                ? null
                : (elementIndex: centerOn, charIndex: 0),
          ))
            [for (final fragment in page.fragments) fragment.elementIndex],
        ];
    expect(pagesOf(content), [
      [0, 1, 2],
    ]);
    final titled = applyVolumeTitlePage(content);
    expect(titled.elements, hasLength(3));
    expect(pagesOf(titled), [
      [0],
      [1, 2],
    ]);
    expect(pagesOf(titled, centerOn: 2), [
      [0],
      [1, 2],
    ]);
  });

  test('只有每卷第一章才有卷名页', () {
    Volume volume(int id, List<int> chapters) => Volume(
          id: id,
          title: '卷$id',
          chapters: [
            for (final chapter in chapters)
              Chapter(
                id: chapter,
                novelId: 1,
                volumeId: id,
                title: '话$chapter',
                limitLv: 0,
                cost: 0,
                createdTime: DateTime(2026),
                updatedTime: DateTime(2026),
              ),
          ],
        );
    final volumes = [
      volume(1, [11, 12]),
      volume(2, []),
      volume(3, [31]),
    ];
    expect(
      [11, 12, 31, 99].where((id) => isFirstChapterOfVolume(volumes, id)),
      [11, 31],
    );
  });
}
