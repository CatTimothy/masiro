import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';

/// 一页的内容范围。
///
/// 文字页用 `[start, end)` 表示该元素内的字符区间；图片页整页显示一张图。
class PageSlice {
  final int elementIndex;
  final int start;
  final int end;
  final bool isImage;

  const PageSlice({
    required this.elementIndex,
    required this.start,
    required this.end,
    required this.isImage,
  });

  @override
  String toString() =>
      'PageSlice(element: $elementIndex, $start-$end, image: $isImage)';
}

/// 把一章内容按「可视区域」切成一页页。
///
/// 用 [TextPainter] 按行测量：先算出每行的字符起点，再按高度把行装进页里。
/// 这样滚动模式和翻页模式共用同一套排版结果，切换方向时进度也能对上。
List<PageSlice> paginateChapter({
  required List<ChapterContentElement> elements,
  required TextStyle style,
  required double width,
  required double height,
}) {
  final slices = <PageSlice>[];
  if (width <= 0 || height <= 0) {
    return slices;
  }

  for (var index = 0; index < elements.length; index++) {
    final element = elements[index];
    switch (element) {
      case ImageContent():
        // 图片整页显示，避免被切成两半。
        slices.add(
          PageSlice(elementIndex: index, start: 0, end: 0, isImage: true),
        );
      case TextContent():
        final text = element.text;
        if (text.trim().isEmpty) {
          continue;
        }
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width);
        final metrics = painter.computeLineMetrics();
        if (metrics.isEmpty) {
          continue;
        }

        // 每行的字符起点 + 行高。
        final lineStartChars = <int>[];
        final lineHeights = <double>[];
        var y = 0.0;
        for (final metric in metrics) {
          final probe = painter.getPositionForOffset(
            Offset(0, y + metric.height / 2),
          );
          lineStartChars.add(probe.offset);
          lineHeights.add(metric.height);
          y += metric.height;
        }

        var line = 0;
        while (line < metrics.length) {
          var used = 0.0;
          var endLine = line;
          while (endLine < metrics.length &&
              used + lineHeights[endLine] <= height) {
            used += lineHeights[endLine];
            endLine++;
          }
          // 一页至少放一行，否则会因为行高大于可视高度而卡死。
          if (endLine == line) {
            endLine = line + 1;
          }
          final startChar = lineStartChars[line];
          final endChar =
              endLine < metrics.length ? lineStartChars[endLine] : text.length;
          slices.add(
            PageSlice(
              elementIndex: index,
              start: startChar,
              end: endChar,
              isImage: false,
            ),
          );
          line = endLine;
        }
    }
  }

  return slices;
}
