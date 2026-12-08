import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/response/chapter_detail_response.dart';
import 'package:masiro/data/repository/adapter/chapter_detail_response_adapter.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/misc/render.dart';

ChapterDetail _parse(String body, {String title = '测试小节'}) {
  final response = ChapterDetailResponse(
    chapterId: 1,
    title: title,
    textContent: '',
    csrfToken: '',
    volumes: const [],
    chapters: const [],
    rawHtml: '<div class="nvl-content"><p>$body</p></div>',
    paymentInfo: null,
  );
  return chapterDetailResponseToChapterDetail(response);
}

void main() {
  test('ruby 注音：正文只留被注音的字，标注单独记录', () {
    final detail = _parse(
      '低仿<ruby>同胞<rp>(</rp><rt>Friend</rt><rp>)</rp></ruby>天晴。',
    );
    final text = detail.content.elements.whereType<TextContent>().single;

    expect(text.text, '低仿同胞天晴。');
    final note = text.notes.single;
    expect(text.text.substring(note.start, note.end), '同胞');
    expect(note.note, 'Friend');
  });

  test('多个注音都能定位', () {
    final detail = _parse(
      '<ruby>切换<rp>(</rp><rt>Switch</rt><rp>)</rp></ruby>'
      '和<ruby>临战<rp>(</rp><rt>Active</rt><rp>)</rp></ruby>。',
    );
    final text = detail.content.elements.whereType<TextContent>().single;

    expect(text.text, '切换和临战。');
    expect(
      text.notes
          .map(
            (note) =>
                '${text.text.substring(note.start, note.end)}=${note.note}',
          )
          .toList(),
      ['切换=Switch', '临战=Active'],
    );
  });

  test('带注音的段落行高更大，给标注留空间', () {
    const style = TextStyle(fontSize: 20);
    final plain = TextContent(text: '普通段落');
    final ruby = TextContent(
      text: '同胞',
      notes: const [RubyNote(start: 0, end: 2, note: 'Friend')],
    );

    final plainHeight = chapterTextSpan(plain, style).style?.height;
    final spans = <TextSpan>[];
    chapterTextSpan(ruby, style).visitChildren((InlineSpan child) {
      if (child is TextSpan) {
        spans.add(child);
      }
      return true;
    });
    // 只有注音的第一个字加高（行高取行内最大值 → 只有那一行变高）
    final first = spans.firstWhere((span) => span.text == '同');
    expect(first.style?.height, isNotNull);
    expect(first.style!.height!, greaterThan(plainHeight ?? 1.45));

    // 同一个注音后面的字保持普通行高
    final rest = spans.firstWhere((span) => span.text == '胞');
    expect(rest.style?.height, plainHeight);
  });

  test('分页片段里的注音区间按片段裁剪', () {
    final element = TextContent(
      text: '切换和临战。',
      notes: const [
        RubyNote(start: 0, end: 2, note: 'Switch'),
        RubyNote(start: 3, end: 5, note: 'Active'),
      ],
    );

    final runs = rubyRunsFor(element, start: 1, end: 4);

    expect(runs, hasLength(2));
    expect(runs[0].start, 0);
    expect(runs[0].end, 1);
    expect(runs[0].note, 'Switch');
    expect(runs[1].start, 2);
    expect(runs[1].end, 3);
    expect(runs[1].note, 'Active');
  });
}
