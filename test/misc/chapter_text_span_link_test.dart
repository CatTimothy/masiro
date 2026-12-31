import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/response/chapter_detail_response.dart';
import 'package:masiro/data/repository/adapter/chapter_detail_response_adapter.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/misc/render.dart';

List<(String, String)> _links(TextContent element, {int? start, int? end}) {
  final result = <(String, String)>[];
  final recognizers = <TapGestureRecognizer, String>{};
  chapterTextSpan(
    element,
    const TextStyle(fontSize: 16),
    start: start,
    end: end,
    linkRecognizer: (url) {
      final recognizer = TapGestureRecognizer();
      recognizers[recognizer] = url;
      return recognizer;
    },
  ).visitChildren((span) {
    if (span is TextSpan && span.recognizer != null) {
      result.add((span.text!, recognizers[span.recognizer]!));
    }
    return true;
  });
  for (final recognizer in recognizers.keys) {
    recognizer.dispose();
  }
  return result;
}

void main() {
  test('正文里 <a> 的文字可以点击，缩进后位置仍对得上', () {
    final detail = chapterDetailResponseToChapterDetail(
      ChapterDetailResponse.fromHtml(
        '<div class="nvl-content"><p>前文<a href="/admin/novelView?novel_id=5">'
        '<b>上一</b>部</a>和<a href="#top">顶部</a></p></div>',
      ),
    );
    final content = applyFirstLineIndent(detail.content, true);
    final text = content.elements.whereType<TextContent>().single;
    expect(text.text, '　　前文上一部和顶部');
    expect(_links(text), [
      ('上一', '/admin/novelView?novel_id=5'),
      ('部', '/admin/novelView?novel_id=5'),
    ]);
    final vertical = applyVerticalPunctuation(content);
    expect(_links(vertical.elements.last as TextContent), hasLength(2));
  });

  test('网址跨页时两半都指向完整网址', () {
    final text = TextContent(text: '看https://example.com/abc');
    const url = 'https://example.com/abc';
    expect(_links(text, end: 10), [('https://e', url)]);
    expect(_links(text, start: 10), [('xample.com/abc', url)]);
  });

  test('linkifies URLs and keeps ruby runs', () {
    final element = TextContent(
      text: '看 https://example.com/a?b=1 和 https://x.test 结束',
      notes: const [RubyNote(start: 0, end: 1, note: 'kan')],
    );
    final urls = <String>[];
    final recognizers = <TapGestureRecognizer>[];
    final span = chapterTextSpan(
      element,
      const TextStyle(fontSize: 16),
      linkColor: Colors.blue,
      linkRecognizer: (url) {
        urls.add(url);
        final recognizer = TapGestureRecognizer();
        recognizers.add(recognizer);
        return recognizer;
      },
    );

    final linked = <TextSpan>[];
    span.visitChildren((child) {
      if (child is TextSpan && child.recognizer != null) {
        linked.add(child);
      }
      return true;
    });

    expect(urls, ['https://example.com/a?b=1', 'https://x.test']);
    expect(linked.map((s) => s.text).toList(), urls);
    expect(
      linked,
      everyElement(
        predicate<TextSpan>(
          (span) =>
              span.style?.decoration == TextDecoration.underline &&
              span.style?.color == Colors.blue,
        ),
      ),
    );

    for (final recognizer in recognizers) {
      recognizer.dispose();
    }
  });

  testWidgets('link recognizer wins over page tap detector', (tester) async {
    var parentTapped = false;
    var linkTapped = false;
    final recognizer = TapGestureRecognizer()..onTap = () => linkTapped = true;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => parentTapped = true,
            child: Center(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'https://example.com',
                      style: const TextStyle(
                        color: Colors.blue,
                        decoration: TextDecoration.underline,
                      ),
                      recognizer: recognizer,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(Text));
    await tester.pump();
    expect(linkTapped, isTrue);
    expect(parentTapped, isFalse);
    recognizer.dispose();
  });

  testWidgets('link recognizer still works under SelectionArea', (tester) async {
    var linkTapped = false;
    final recognizer = TapGestureRecognizer()..onTap = () => linkTapped = true;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SelectionArea(
            child: Center(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'https://example.com',
                      style: const TextStyle(
                        color: Colors.blue,
                        decoration: TextDecoration.underline,
                      ),
                      recognizer: recognizer,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(Text));
    await tester.pump();
    expect(linkTapped, isTrue);
    recognizer.dispose();
  });
}
