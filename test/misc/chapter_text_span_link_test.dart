import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/misc/render.dart';

void main() {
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
