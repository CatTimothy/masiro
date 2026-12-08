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

/// 排版单元：一行文字、一张图片、或标题后的固定间距。
enum _BlockKind { text, image, gap }

class _Block {
  final _BlockKind kind;
  final int elementIndex;
  final int start;
  final int end;
  final double height;

  const _Block({
    required this.kind,
    required this.elementIndex,
    required this.start,
    required this.end,
    required this.height,
  });
}

/// 把一章内容切成「刚好一屏」的页。
///
/// 关键点：**跨元素累积高度**。早期实现按元素单独分页，导致每个段落
/// 结尾都会换页，一页只剩几行字。
///
/// [includeBlankText] 对应阅读设置「显示原文空白」：为 true 时纯空白段落
/// 也参与分页（原文段落间的空行会显示出来），为 false 时跳过。
///
/// [centerOn] 用于「换字号 / 旋转屏幕 / 切换空白开关」后的重排：传当前位置时，
/// 分页会以它为锚点、往前后各排半页，让它落在这一页的**中间**。
List<ReaderPage> paginateChapter({
  required List<ChapterContentElement> elements,
  required TextStyle style,
  required double width,
  required double height,
  bool includeBlankText = false,
  ({int elementIndex, int charIndex})? centerOn,
  bool alignToStart = false,
}) {
  if (width <= 0 || height <= 0) {
    return const [];
  }
  final blocks = _buildBlocks(
    elements: elements,
    style: style,
    width: width,
    includeBlankText: includeBlankText,
  );
  if (blocks.isEmpty) {
    return const [];
  }
  if (centerOn == null) {
    return _packForward(blocks, 0, height);
  }
  final anchorIndex = _blockIndexFor(blocks, centerOn);
  if (anchorIndex == null) {
    return _packForward(blocks, 0, height);
  }
  // alignToStart：锚点就是这一页的第一行（旋转/换字号时保证页首不变）。
  // 否则从锚点往前退半页，让锚点落在页面中间。
  var startIndex = anchorIndex;
  var used = alignToStart ? height : 0.0;
  while (!alignToStart && startIndex > 0 && used < height / 2) {
    final previous = blocks[startIndex - 1];
    if (previous.kind == _BlockKind.image) {
      break;
    }
    used += previous.height;
    startIndex--;
  }
  final before = _packBackward(blocks, startIndex, height);
  final after = _packForward(blocks, startIndex, height);
  return <ReaderPage>[...before, ...after];
}

/// 把内容拆成排版单元（行 / 图片 / 标题间距）。
List<_Block> _buildBlocks({
  required List<ChapterContentElement> elements,
  required TextStyle style,
  required double width,
  required bool includeBlankText,
}) {
  final blocks = <_Block>[];
  for (var index = 0; index < elements.length; index++) {
    final element = elements[index];
    switch (element) {
      case ImageContent():
        // 图片独占一页：由分页器单独成页。
        blocks.add(
          _Block(
            kind: _BlockKind.image,
            elementIndex: index,
            start: 0,
            end: 0,
            height: 0,
          ),
        );
      case HeadingContent():
        _addTextBlocks(blocks, index, element, style, width);
        blocks.add(
          _Block(
            kind: _BlockKind.gap,
            elementIndex: -1,
            start: 0,
            end: 0,
            height: chapterHeadingGap(style),
          ),
        );
      case TextContent():
        if (!includeBlankText && isBlankTextElement(element)) {
          continue;
        }
        _addTextBlocks(blocks, index, element, style, width);
    }
  }
  return blocks;
}

/// 把一个文字元素按行拆成块。
void _addTextBlocks(
  List<_Block> blocks,
  int index,
  ChapterContentElement element,
  TextStyle style,
  double width,
) {
  final span = chapterTextSpan(element, style);
  final text = span.toPlainText();
  if (text.isEmpty) {
    return;
  }
  final painter = TextPainter(
    text: span,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width);
  final metrics = painter.computeLineMetrics();
  if (metrics.isEmpty) {
    return;
  }
  final lineStartChars = <int>[];
  var y = 0.0;
  for (final metric in metrics) {
    lineStartChars.add(
      painter.getPositionForOffset(Offset(0, y + metric.height / 2)).offset,
    );
    y += metric.height;
  }
  for (var line = 0; line < metrics.length; line++) {
    final start = lineStartChars[line];
    final end = line + 1 < lineStartChars.length
        ? lineStartChars[line + 1]
        : text.length;
    blocks.add(
      _Block(
        kind: _BlockKind.text,
        elementIndex: index,
        start: start,
        end: end,
        height: metrics[line].height,
      ),
    );
  }
}

/// 找到锚点所在的块下标（取包含该字符的那一行）。
int? _blockIndexFor(
  List<_Block> blocks,
  ({int elementIndex, int charIndex}) anchor,
) {
  int? found;
  for (var i = 0; i < blocks.length; i++) {
    final block = blocks[i];
    if (block.kind != _BlockKind.text) {
      continue;
    }
    if (block.elementIndex < anchor.elementIndex) {
      found = i;
      continue;
    }
    if (block.elementIndex == anchor.elementIndex) {
      if (block.end <= anchor.charIndex) {
        found = i;
        continue;
      }
      return i;
    }
    break;
  }
  return found;
}

/// 把块合成一页（同一元素相邻的行合并成一个片段）。
ReaderPage _pageOf(List<_Block> blocks) {
  final fragments = <PageFragment>[];
  for (final block in blocks) {
    if (block.kind != _BlockKind.text) {
      continue;
    }
    if (fragments.isNotEmpty) {
      final last = fragments.last;
      if (!last.isImage && last.elementIndex == block.elementIndex) {
        fragments[fragments.length - 1] = PageFragment(
          elementIndex: last.elementIndex,
          start: last.start,
          end: block.end,
          isImage: false,
        );
        continue;
      }
    }
    fragments.add(
      PageFragment(
        elementIndex: block.elementIndex,
        start: block.start,
        end: block.end,
        isImage: false,
      ),
    );
  }
  return ReaderPage(fragments);
}

List<ReaderPage> _packForward(
  List<_Block> blocks,
  int from,
  double height,
) {
  final pages = <ReaderPage>[];
  var current = <_Block>[];
  var used = 0.0;

  void flush() {
    if (current.isEmpty) {
      return;
    }
    final page = _pageOf(current);
    if (page.fragments.isNotEmpty) {
      pages.add(page);
    }
    current = <_Block>[];
    used = 0;
  }

  var i = from;
  while (i < blocks.length) {
    final block = blocks[i];
    if (block.kind == _BlockKind.image) {
      flush();
      pages.add(
        ReaderPage([
          PageFragment(
            elementIndex: block.elementIndex,
            start: 0,
            end: 0,
            isImage: true,
          ),
        ]),
      );
      i++;
      continue;
    }
    if (block.kind == _BlockKind.gap) {
      if (current.isNotEmpty && used + block.height > height) {
        flush();
      }
      used += block.height;
      i++;
      continue;
    }
    if (current.isNotEmpty && used + block.height > height) {
      flush();
    }
    current.add(block);
    used += block.height;
    i++;
    if (used >= height - 1) {
      flush();
    }
  }
  flush();
  return pages;
}

/// 从 [to] 往前排页（只排 [to] 之前的内容），返回按顺序排列的页。
List<ReaderPage> _packBackward(
  List<_Block> blocks,
  int to,
  double height,
) {
  final pages = <ReaderPage>[];
  var current = <_Block>[];
  var used = 0.0;

  void flush() {
    if (current.isEmpty) {
      return;
    }
    final page = _pageOf(current);
    if (page.fragments.isNotEmpty) {
      pages.insert(0, page);
    }
    current = <_Block>[];
    used = 0;
  }

  var i = to - 1;
  while (i >= 0) {
    final block = blocks[i];
    if (block.kind == _BlockKind.image) {
      flush();
      pages.insert(
        0,
        ReaderPage([
          PageFragment(
            elementIndex: block.elementIndex,
            start: 0,
            end: 0,
            isImage: true,
          ),
        ]),
      );
      i--;
      continue;
    }
    if (block.kind == _BlockKind.gap) {
      if (current.isNotEmpty && used + block.height > height) {
        flush();
      }
      used += block.height;
      i--;
      continue;
    }
    if (current.isNotEmpty && used + block.height > height) {
      flush();
    }
    current.insert(0, block);
    used += block.height;
    i--;
    if (used >= height - 1) {
      flush();
    }
  }
  flush();
  return pages;
}
