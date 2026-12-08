import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/misc/render.dart';

/// 一页里的一段内容：文字用元素内字符区间表示，图片整段占位。
class PageFragment {
  final int elementIndex;
  final int start;
  final int end;
  final bool isImage;

  const PageFragment({
    required this.elementIndex,
    required this.start,
    required this.end,
    required this.isImage,
  });
}

/// 一页可以由多个元素拼成（多个短段落会填满同一页）。
class ReaderPage {
  final List<PageFragment> fragments;

  const ReaderPage(this.fragments);

  PageFragment get anchor => fragments.first;
}

/// 把一章内容切成「刚好一屏」的页。
///
/// 关键点：**跨元素累积高度**。早期实现按元素单独分页，导致每个段落
/// 结尾都会换页，一页只剩几行字。
///
/// [includeBlankText] 对应阅读设置「显示原文空白」：为 true 时纯空白段落
/// 也参与分页（原文段落间的空行会显示出来），为 false 时跳过。
List<ReaderPage> paginateChapter({
  required List<ChapterContentElement> elements,
  required TextStyle style,
  required double width,
  required double height,
  bool includeBlankText = false,
}) {
  final pages = <ReaderPage>[];
  if (width <= 0 || height <= 0) {
    return pages;
  }

  var currentFragments = <PageFragment>[];
  var usedHeight = 0.0;

  void flush() {
    if (currentFragments.isNotEmpty) {
      pages.add(ReaderPage(currentFragments));
      currentFragments = <PageFragment>[];
      usedHeight = 0;
    }
  }

  /// 把一个文字元素（正文段落或标题块）按行切进当前页。
  void paginateText(int index, InlineSpan span) {
    final text = span.toPlainText();
    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    final metrics = painter.computeLineMetrics();
    if (metrics.isEmpty) {
      return;
    }

    final lineStartChars = <int>[];
    final lineHeights = <double>[];
    var y = 0.0;
    for (final metric in metrics) {
      lineStartChars.add(
        painter
            .getPositionForOffset(Offset(0, y + metric.height / 2))
            .offset,
      );
      lineHeights.add(metric.height);
      y += metric.height;
    }

    var line = 0;
    while (line < metrics.length) {
      final remaining = height - usedHeight;
      var used = 0.0;
      var endLine = line;
      while (endLine < metrics.length &&
          used + lineHeights[endLine] <= remaining) {
        used += lineHeights[endLine];
        endLine++;
      }
      // 当前页一行都放不下：换页重试；若新页也放不下，至少放一行防死循环。
      if (endLine == line) {
        if (currentFragments.isNotEmpty) {
          flush();
          continue;
        }
        endLine = line + 1;
      }
      final startChar = lineStartChars[line];
      final endChar =
          endLine < metrics.length ? lineStartChars[endLine] : text.length;
      currentFragments.add(
        PageFragment(
          elementIndex: index,
          start: startChar,
          end: endChar,
          isImage: false,
        ),
      );
      usedHeight += lineHeights
          .sublist(line, endLine)
          .fold<double>(0, (sum, value) => sum + value);
      line = endLine;
      if (usedHeight >= height - 1) {
        flush();
      }
    }
  }

  for (var index = 0; index < elements.length; index++) {
    final element = elements[index];
    switch (element) {
      case ImageContent():
        // 图片各自占一页，避免被裁切。
        flush();
        pages.add(
          ReaderPage([
            PageFragment(elementIndex: index, start: 0, end: 0, isImage: true),
          ]),
        );
      case HeadingContent():
        paginateText(index, chapterTextSpan(element, style));
        // 标题与正文之间固定留一行间距（与「显示原文空白」开关无关）。
        usedHeight += chapterHeadingGap(style);
        if (usedHeight >= height - 1) {
          flush();
        }
      case TextContent():
        if (!includeBlankText && isBlankTextElement(element)) {
          continue;
        }
        paginateText(index, chapterTextSpan(element, style));
    }
  }

  flush();
  return pages;
}
