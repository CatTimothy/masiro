import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/misc/chapter_search.dart';
import 'package:masiro/misc/render.dart';

bool _hasBackground(InlineSpan span, Color color) {
  if (span is! TextSpan) {
    return false;
  }
  if (span.style?.backgroundColor == color) {
    return true;
  }
  return (span.children ?? const <InlineSpan>[]).any(
    (child) => _hasBackground(child, color),
  );
}

void main() {
  test('首行缩进后的搜索位置使用渲染文本下标', () {
    final raw = ChapterContent(
      elements: <ChapterContentElement>[
        TextContent(text: '测试搜索词，测试搜索。'),
      ],
    );
    final prepared = applyFirstLineIndent(raw, true);
    final text = (prepared.elements.first as TextContent).text;
    final hits = findChapterSearchHits(prepared, '测试');

    expect(text.startsWith('　　'), isTrue);
    expect(hits.length, 2);
    expect(hits.first.start, 2);
    expect(hits.first.end, 4);
    expect(text.substring(hits.first.start, hits.first.end), '测试');
    expect(hits.last.start, text.lastIndexOf('测试'));
  });

  test('搜索区间在文本 Span 中以后台主题色高亮', () {
    final element = TextContent(text: '你好搜索世界搜索');
    const color = Color(0xFF123456);
    final span = chapterTextSpan(
      element,
      const TextStyle(fontSize: 16),
      searchRanges: const <TextSearchRange>[
        TextSearchRange(start: 2, end: 4),
        TextSearchRange(start: 6, end: 8),
      ],
      searchHighlightColor: color,
    );

    expect(span.toPlainText(), '你好搜索世界搜索');
    expect(_hasBackground(span, color), isTrue);
  });

  test('分页片段只高亮落在片段内的部分', () {
    final element = TextContent(text: '你好搜索世界');
    const color = Color(0xFF123456);
    final span = chapterTextSpan(
      element,
      const TextStyle(fontSize: 16),
      start: 1,
      end: 5,
      searchRanges: const <TextSearchRange>[
        TextSearchRange(start: 2, end: 4),
      ],
      searchHighlightColor: color,
    );

    expect(span.toPlainText(), '好搜索世');
    expect(_hasBackground(span, color), isTrue);
  });
}
