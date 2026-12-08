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
  test('ruby 注音保留文字并记录标注区间（括号内容变小字）', () {
    final detail = _parse(
      '低仿<ruby>同胞<rp>(</rp><rt>Friend</rt><rp>)</rp></ruby>天晴。',
    );
    final text = detail.content.elements.whereType<TextContent>().single;

    expect(text.text, '低仿同胞(Friend)天晴。');
    expect(text.notes, hasLength(1));
    final note = text.notes.single;
    expect(text.text.substring(note.start, note.end), '(Friend)');
  });

  test('渲染用的 span 里，注音比正文小一号字', () {
    final detail = _parse(
      '好<ruby>同胞<rp>(</rp><rt>Friend</rt><rp>)</rp></ruby>啊。',
    );
    final text = detail.content.elements.whereType<TextContent>().single;
    final span = chapterTextSpan(text, const TextStyle(fontSize: 20));

    final runs = <String>[];
    final sizes = <double?>[];
    span.visitChildren((InlineSpan child) {
      if (child is TextSpan) {
        runs.add(child.text ?? '');
        sizes.add(child.style?.fontSize);
      }
      return true;
    });

    expect(runs.join(), text.text);
    final noteIndex = runs.indexWhere((run) => run.contains('Friend'));
    expect(noteIndex, isNonNegative);
    expect(sizes[noteIndex], lessThan(20));
  });

  test('连续文本里的多个注音都能定位', () {
    final detail = _parse(
      '<ruby>切换<rp>(</rp><rt>Switch</rt><rp>)</rp></ruby>'
      '和<ruby>临战<rp>(</rp><rt>Active</rt><rp>)</rp></ruby>。',
    );
    final text = detail.content.elements.whereType<TextContent>().single;

    expect(text.text, '切换(Switch)和临战(Active)。');
    expect(text.notes, hasLength(2));
    expect(
      text.notes
          .map((note) => text.text.substring(note.start, note.end))
          .toList(),
      ['(Switch)', '(Active)'],
    );
  });
}
