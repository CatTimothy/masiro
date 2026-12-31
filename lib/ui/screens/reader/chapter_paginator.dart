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

  /// 文字占用的高度（图片页为 0），章末评论区据此接在正文后面。
  final double used;

  const ReaderPage(this.fragments, {this.used = 0});

  PageFragment get anchor => fragments.first;
}

/// 排版单元：一行文字、一张图片、标题后的固定间距，或强制换页。
enum _BlockKind { text, image, gap, pageBreak }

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
/// 紧邻图片的空白段落例外：图片独占整页，空白段落在图片之间/前后只会变成
/// 一张全白的空页，无论该设置是否开启都跳过。
///
/// [centerOn] 用于「换字号 / 旋转屏幕 / 切换空白开关」后的重排：传当前位置时，
/// 分页会以它为锚点、往前后各排半页，让它落在这一页的**中间**。
///
/// [tailReserve] 大于 0 时，最后一页正文之后至少留出这么高的空白（放章末
/// 评论区）；放不下就把末尾几行移到新的一页。图片页由调用方缩小图片让位。
List<ReaderPage> paginateChapter({
  required List<ChapterContentElement> elements,
  required TextStyle style,
  required double width,
  required double height,
  bool includeBlankText = false,
  ({int elementIndex, int charIndex})? centerOn,
  bool alignToStart = false,
  double tailReserve = 0,
  Locale? locale,
}) {
  if (width <= 0 || height <= 0) {
    return const [];
  }
  final blocks = _buildBlocks(
    elements: elements,
    style: style,
    width: width,
    includeBlankText: includeBlankText,
    locale: locale,
  );
  if (blocks.isEmpty) {
    return const [];
  }
  if (centerOn == null) {
    return _packForward(blocks, 0, height, tailReserve);
  }
  final anchorIndex = _blockIndexFor(blocks, centerOn);
  if (anchorIndex == null) {
    return _packForward(blocks, 0, height, tailReserve);
  }
  if (alignToStart) {
    // 旋转/换字号：从锚点字符处切一行，保证新页第一行从同一个字开始。
    final block = blocks[anchorIndex];
    if (block.start < centerOn.charIndex) {
      blocks[anchorIndex] = _Block(
        kind: block.kind,
        elementIndex: block.elementIndex,
        start: centerOn.charIndex,
        end: block.end,
        height: block.height,
      );
    }
  }
  // alignToStart：锚点就是这一页的第一行（旋转/换字号时保证页首不变）。
  // 否则从锚点往前退半页，让锚点落在页面中间。
  var startIndex = anchorIndex;
  var used = alignToStart ? height : 0.0;
  while (!alignToStart && startIndex > 0 && used < height / 2) {
    final previous = blocks[startIndex - 1];
    if (previous.kind == _BlockKind.image ||
        previous.kind == _BlockKind.pageBreak) {
      break;
    }
    used += previous.height;
    startIndex--;
  }
  final before = _packBackward(blocks, startIndex, height);
  final after = _packForward(blocks, startIndex, height, tailReserve);
  return <ReaderPage>[...before, ...after];
}

/// 把内容拆成排版单元（行 / 图片 / 标题间距）。
List<_Block> _buildBlocks({
  required List<ChapterContentElement> elements,
  required TextStyle style,
  required double width,
  required bool includeBlankText,
  required Locale? locale,
}) {
  final blocks = <_Block>[];
  final blankNearImage = includeBlankText
      ? _blankTextAdjacentToImage(elements)
      : const <int>{};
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
        if (element.text.isEmpty) {
          continue;
        }
        _addHeadingBlock(blocks, index, element, style, width, locale);
        if (element.ownPage) {
          blocks.add(
            const _Block(
              kind: _BlockKind.pageBreak,
              elementIndex: -1,
              start: 0,
              end: 0,
              height: 0,
            ),
          );
          continue;
        }
        blocks.add(
          _Block(
            kind: _BlockKind.gap,
            elementIndex: -1,
            start: 0,
            end: 0,
            // 与渲染一致：间距按标题字号算。
            height: chapterHeadingGap(
              chapterHeadingStyle(style, element.level),
            ),
          ),
        );
      case TextContent():
        if (isBlankTextElement(element) &&
            (!includeBlankText || blankNearImage.contains(index))) {
          continue;
        }
        _addTextBlocks(blocks, index, element, style, width, locale);
    }
  }
  return blocks;
}

/// 找出「紧邻图片」的纯空白文本元素下标。
///
/// 只看最近的可见元素：图片、标题、非空文本。这样图片前后连续的多个空白
/// 段落会整组被识别出来，避免其中某个空白段单独占一页。
Set<int> _blankTextAdjacentToImage(List<ChapterContentElement> elements) {
  final result = <int>{};
  bool isVisible(ChapterContentElement element) {
    if (element is ImageContent || element is HeadingContent) {
      return true;
    }
    return element is TextContent && !isBlankTextElement(element);
  }

  int? previousVisible;
  for (var i = 0; i < elements.length; i++) {
    final element = elements[i];
    if (isVisible(element)) {
      previousVisible = i;
    } else if (element is TextContent &&
        isBlankTextElement(element) &&
        previousVisible != null &&
        elements[previousVisible] is ImageContent) {
      result.add(i);
    }
  }
  int? nextVisible;
  for (var i = elements.length - 1; i >= 0; i--) {
    final element = elements[i];
    if (isVisible(element)) {
      nextVisible = i;
    } else if (element is TextContent &&
        isBlankTextElement(element) &&
        nextVisible != null &&
        elements[nextVisible] is ImageContent) {
      result.add(i);
    }
  }
  return result;
}

/// 标题整段作为一块：渲染时也是整段输出，拆到两页会重复显示并超出页面。
void _addHeadingBlock(
  List<_Block> blocks,
  int index,
  HeadingContent element,
  TextStyle style,
  double width,
  Locale? locale,
) {
  if (element.text.isEmpty) {
    return;
  }
  final painter = TextPainter(
    text: chapterTextSpan(element, style),
    textDirection: TextDirection.ltr,
    locale: locale,
  )..layout(maxWidth: width);
  blocks.add(
    _Block(
      kind: _BlockKind.text,
      elementIndex: index,
      start: 0,
      end: element.text.length,
      height: painter.height,
    ),
  );
  painter.dispose();
}

/// 把一个文字元素按行拆成块。
void _addTextBlocks(
  List<_Block> blocks,
  int index,
  ChapterContentElement element,
  TextStyle style,
  double width,
  Locale? locale,
) {
  final span = chapterTextSpan(element, style);
  final text = span.toPlainText();
  if (text.isEmpty) {
    return;
  }
  final painter = TextPainter(
    text: span,
    textDirection: TextDirection.ltr,
    // 渲染时 Text 会带上界面语言，它影响中文字体的选择。
    locale: locale,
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
  final firstBlock = blocks.length;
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
  if (element is TextContent && element.notes.isNotEmpty) {
    _mergeRubyLines(blocks, index, element.notes, firstBlock);
  }
}

/// 注音（ruby）不能被分页切开：被注音文字跨行时，把这几行合成一个块，
/// 保证「文字 + 上方标注」总在同一页里。
void _mergeRubyLines(
  List<_Block> blocks,
  int elementIndex,
  List<RubyNote> notes,
  int firstBlock,
) {
  for (final note in notes) {
    var first = -1;
    var last = -1;
    for (var i = firstBlock; i < blocks.length; i++) {
      final block = blocks[i];
      if (block.elementIndex != elementIndex) {
        continue;
      }
      if (block.end <= note.start || block.start >= note.end) {
        continue;
      }
      if (first < 0) {
        first = i;
      }
      last = i;
    }
    if (first < 0 || last <= first) {
      continue;
    }
    var height = 0.0;
    for (var i = first; i <= last; i++) {
      height += blocks[i].height;
    }
    blocks.replaceRange(
      first,
      last + 1,
      [
        _Block(
          kind: _BlockKind.text,
          elementIndex: elementIndex,
          start: blocks[first].start,
          end: blocks[last].end,
          height: height,
        ),
      ],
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
  return ReaderPage(
    fragments,
    used: blocks.fold(0, (sum, block) => sum + block.height),
  );
}

List<ReaderPage> _packForward(
  List<_Block> blocks,
  int from,
  double height,
  double tailReserve,
) {
  final pages = <ReaderPage>[];
  var current = <_Block>[];
  var used = 0.0;
  // 最后一页的所有块（含间距）；图片页为空。
  var last = const <_Block>[];

  void flush() {
    if (current.isEmpty) {
      return;
    }
    final page = _pageOf(current);
    if (page.fragments.isNotEmpty) {
      pages.add(page);
      last = current;
    }
    current = <_Block>[];
    used = 0;
  }

  var i = from;
  while (i < blocks.length) {
    final block = blocks[i];
    if (block.kind == _BlockKind.image) {
      flush();
      last = const [];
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
    if (block.kind == _BlockKind.pageBreak) {
      flush();
      i++;
      continue;
    }
    if (block.kind == _BlockKind.gap) {
      if (current.isNotEmpty && used + block.height > height) {
        flush();
      }
      if (current.isNotEmpty) {
        current.add(block);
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
  if (tailReserve > 0 && last.isNotEmpty) {
    pages
      ..removeLast()
      ..addAll(_splitForTail(last, height, tailReserve));
  }
  return pages;
}

/// 最后一页放不下章末评论区时，把末尾最多三行移到新的一页。
List<ReaderPage> _splitForTail(
  List<_Block> blocks,
  double height,
  double tailReserve,
) {
  double heightOf(Iterable<_Block> part) =>
      part.fold(0, (sum, block) => sum + block.height);
  if (heightOf(blocks) + tailReserve <= height) {
    return [_pageOf(blocks)];
  }
  var split = blocks.length;
  var lines = 0;
  while (split > 1 && lines < 3) {
    if (lines > 0 &&
        heightOf(blocks.skip(split - 1)) + tailReserve > height) {
      break;
    }
    split--;
    if (blocks[split].kind == _BlockKind.text) {
      lines++;
    }
  }
  if (lines == 0 || split == blocks.length) {
    return [_pageOf(blocks)];
  }
  return [
    _pageOf(blocks.sublist(0, split)),
    _pageOf(blocks.sublist(split)),
  ];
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
    if (block.kind == _BlockKind.pageBreak) {
      flush();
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
