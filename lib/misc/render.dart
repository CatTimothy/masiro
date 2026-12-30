import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/misc/web_link.dart';
import 'package:masiro/misc/zh_conversion.dart';

/// 纯空白文本元素（正文源码里的换行、缩进、空行）。
///
/// HTML 里这类空白在浏览器中会被折叠；是否显示由阅读设置
/// 「显示原文空白」决定（默认不显示，两模式行为一致）。
bool isBlankTextElement(ChapterContentElement element) =>
    element is TextContent && element.text.trim().isEmpty;

/// 章节标题（大章节 / 小节）的字体样式：比正文大一号、加粗、行距略增。
///
/// 只改字号/字重/行高，不加额外 Padding：分页器、测高与实际渲染用同一套样式，
/// 位置换算才能对得上。
TextStyle chapterHeadingStyle(TextStyle base, int level) {
  final size = base.fontSize ?? 16;
  return base.copyWith(
    fontSize: size * (level <= 1 ? 1.45 : 1.2),
    fontWeight: FontWeight.w600,
    height: 1.5,
  );
}

/// 标题块与正文之间固定的一行空行（不受「显示原文空白」开关影响）。
double chapterHeadingGap(TextStyle base) => (base.fontSize ?? 16) * 0.9;

/// 注音（ruby）标注文字的样式：比正文小一号，行高收紧。
TextStyle rubyNoteStyle(TextStyle base) => base.copyWith(
      fontSize: (base.fontSize ?? 16) * 0.7,
      height: 1,
    );



/// 首行缩进：开启时给没有空格的段落补两个全角空格；
/// 关闭时把段首的空格去掉（视觉上不缩进）。
///
/// 原文自己就带段首空格的段落，开启时保持原样。
ChapterContent applyFirstLineIndent(ChapterContent content, bool enabled) {
  final elements = <ChapterContentElement>[];
  for (final element in content.elements) {
    if (element is! TextContent || element.text.trim().isEmpty) {
      elements.add(element);
      continue;
    }
    final text = element.text;
    var leading = 0;
    while (leading < text.length) {
      final char = text[leading];
      if (char == ' ' || char == '\u3000' || char == '\t') {
        leading++;
      } else {
        break;
      }
    }
    var newText = text;
    var delta = 0;
    if (enabled) {
      if (leading == 0) {
        newText = '　　$text';
        delta = 2;
      }
    } else if (leading > 0) {
      newText = text.substring(leading);
      delta = -leading;
    }
    if (delta == 0) {
      elements.add(element);
      continue;
    }
    elements.add(
      TextContent(
        text: newText,
        notes: <RubyNote>[
          for (final note in element.notes)
            RubyNote(
              start: (note.start + delta).clamp(0, newText.length),
              end: (note.end + delta).clamp(0, newText.length),
              note: note.note,
            ),
        ],
      ),
    );
  }
  return ChapterContent(elements: elements);
}

/// 窄屏时让每一组注音独占一行：在每组注音的文字前补一个换行，
/// 标注才有完整的横向空间，不会被裁掉或叠在一起。
///
/// 宽屏（平板/桌面）不处理，保持原来的行内排版。
ChapterContent applyRubyLineBreaks(ChapterContent content) {
  final elements = <ChapterContentElement>[];
  for (final element in content.elements) {
    if (element is! TextContent || element.notes.isEmpty) {
      elements.add(element);
      continue;
    }
    final text = element.text;
    final buffer = StringBuffer();
    final notes = <RubyNote>[];
    var cursor = 0;
    for (final note in element.notes) {
      if (note.start < cursor || note.start > text.length) {
        continue;
      }
      buffer.write(text.substring(cursor, note.start));
      final needsBreak = buffer.isNotEmpty && !buffer.toString().endsWith('\n');
      if (needsBreak) {
        buffer.write('\n');
      }
      final noteStart = buffer.length;
      buffer.write(text.substring(note.start, note.end));
      notes.add(
        RubyNote(
          start: noteStart,
          end: buffer.length,
          note: note.note,
        ),
      );
      cursor = note.end;
    }
    buffer.write(text.substring(cursor));
    elements.add(TextContent(text: buffer.toString(), notes: notes));
  }
  return ChapterContent(elements: elements);
}

/// 被注音的文字：行高略高一点，给上方的标注留出空间。
///
/// 只作用在注音的那几个字上，靠「行高取行内最大值」只影响这一行；
/// 分页量高和实际渲染用同一个 span，所以不会造成位置漂移。
TextStyle rubyBaseStyle(TextStyle base) => base.copyWith(
      height: (base.height ?? 1.45) + 1.0,
      leadingDistribution: TextLeadingDistribution.even,
    );

/// 一段注音：标注要画在 `span` 里 [start, end) 这些字的上方。
class RubyRun extends Equatable {
  final int start;
  final int end;
  final String note;

  const RubyRun({required this.start, required this.end, required this.note});

  @override
  List<Object?> get props => [start, end, note];
}

/// 取某段文字（可传分页片段区间）里的注音，下标相对 [start]。
List<RubyRun> rubyRunsFor(
  ChapterContentElement element, {
  int? start,
  int? end,
}) {
  if (element is! TextContent || element.notes.isEmpty) {
    return const [];
  }
  final from = (start ?? 0).clamp(0, element.text.length);
  final to = (end ?? element.text.length).clamp(from, element.text.length);
  final runs = <RubyRun>[];
  for (final note in element.notes) {
    final noteStart = note.start.clamp(from, to);
    final noteEnd = note.end.clamp(noteStart, to);
    if (noteEnd <= noteStart) {
      continue;
    }
    runs.add(
      RubyRun(
        start: noteStart - from,
        end: noteEnd - from,
        note: note.note,
      ),
    );
  }
  return runs;
}


/// 中文正文字号下的「一个字」宽度（CJK 为方块字，取 5 个字的平均宽度）。
double cjkCharWidth(TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: '国国国国国', style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width / 5;
  painter.dispose();
  return width <= 0 ? (style.fontSize ?? 16) : width;
}

/// 把可用宽度取整到「整数个字」，返回每行实际使用宽度与左右各加的零头。
({double width, double inset}) cjkColumn(TextStyle style, double available) {
  final charWidth = cjkCharWidth(style);
  if (available <= 0 || charWidth <= 0) {
    return (width: available, inset: 0);
  }
  final columns = (available / charWidth).floor();
  if (columns <= 0) {
    return (width: available, inset: 0);
  }
  // 留半个像素：刚好等于整数个字时，浮点误差会让最后一个字换行，
  // 实际行数比分页时算的多一行。
  final width = math.min(columns * charWidth + 0.5, available);
  return (width: width, inset: (available - width) / 2);
}

/// 文内搜索高亮的一段区间，使用元素内绝对 UTF-16 下标。
class TextSearchRange extends Equatable {
  const TextSearchRange({required this.start, required this.end});

  final int start;
  final int end;

  @override
  List<Object?> get props => [start, end];
}

/// 把一个内容元素转成「渲染与量高共用」的 [TextSpan]。
///
/// 分页量高、位置反推、实际渲染都用它，三者才能一致：
/// - 标题块整段用标题字号；
/// - [start]/[end] 用于分页片段：只渲染区间内的字符。
///
/// 注音（ruby）标注不参与排版：它画在文字上方（见 `ui/.../ruby_text.dart`），
/// 所以量高结果和渲染完全一致，分页与位置不会因此漂移。
TextSpan chapterTextSpan(
  ChapterContentElement element,
  TextStyle style, {
  int? start,
  int? end,
  Color? linkColor,
  TapGestureRecognizer Function(String url)? linkRecognizer,
  List<TextSearchRange>? searchRanges,
  Color? searchHighlightColor,
  List<TextSearchRange>? ttsRanges,
  Color? ttsHighlightColor,
}) {
  if (element is HeadingContent) {
    return TextSpan(
      text: ZhConversion.convert(element.text),
      style: chapterHeadingStyle(style, element.level),
    );
  }
  if (element is! TextContent) {
    return const TextSpan(text: '');
  }
  // 分页的起止是按 UTF-16 下标算的，可能落在代理对（emoji）中间；
  // 直接 substring 会产生半个代理对 → Flutter 报
  // 「string is not well-formed UTF-16」，整页文字渲染失败。
  final from = _alignToCodePoint(element.text, start ?? 0);
  final to = _alignToCodePointEnd(
    element.text,
    (end ?? element.text.length).clamp(from, element.text.length),
  );
  // 简繁转换（字符级 1:1，不改变长度，位置索引不受影响）
  final text = _sanitizeUtf16(
    ZhConversion.convert(element.text.substring(from, to)),
  );
  final baseStyle = style;
  final runs = rubyRunsFor(element, start: from, end: to);
  final links = linkRecognizer == null
      ? const <({int start, int end, String url})>[]
      : _webLinkRanges(text);
  final highlights = _mapSearchRanges(
    searchRanges,
    from: from,
    to: to,
    length: text.length,
  );
  final ttsHighlights = _mapSearchRanges(
    ttsRanges,
    from: from,
    to: to,
    length: text.length,
  );
  if (links.isNotEmpty ||
      highlights.isNotEmpty ||
      ttsHighlights.isNotEmpty) {
    return _chapterTextSpanSegmented(
      text: text,
      style: style,
      runs: runs,
      links: links,
      highlights: highlights,
      highlightColor: searchHighlightColor,
      ttsHighlights: ttsHighlights,
      ttsHighlightColor: ttsHighlightColor,
      linkColor: linkColor,
      linkRecognizer: linkRecognizer,
    );
  }
  if (runs.isEmpty) {
    return TextSpan(text: text, style: baseStyle);
  }
  // 只把被注音的文字换成更高行高的 span → 只有这一行变高。
  final children = <InlineSpan>[];
  var cursor = 0;
  for (final run in runs) {
    if (run.start > cursor) {
      children.add(
        TextSpan(text: text.substring(cursor, run.start), style: baseStyle),
      );
    }
    // 被注音的字用略高的行高 → 只有带标注的那一行变高
    children.add(
      TextSpan(
        text: text.substring(run.start, run.end),
        style: rubyBaseStyle(style),
      ),
    );
    cursor = run.end;
  }
  if (cursor < text.length) {
    children.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }
  return TextSpan(children: children);
}

List<({int start, int end, String url})> _webLinkRanges(String text) {
  final ranges = <({int start, int end, String url})>[];
  for (final match in webLinkPattern.allMatches(text)) {
    final url = match.group(0);
    if (url == null || url.isEmpty) {
      continue;
    }
    ranges.add((start: match.start, end: match.end, url: url));
  }
  return ranges;
}

TextSpan _chapterTextSpanSegmented({
  required String text,
  required TextStyle style,
  required List<RubyRun> runs,
  required List<({int start, int end, String url})> links,
  required List<TextSearchRange> highlights,
  required Color? highlightColor,
  required List<TextSearchRange> ttsHighlights,
  required Color? ttsHighlightColor,
  required Color? linkColor,
  required TapGestureRecognizer Function(String url)? linkRecognizer,
}) {
  final boundaries = <int>{0, text.length};
  for (final run in runs) {
    boundaries
      ..add(run.start)
      ..add(run.end);
  }
  for (final link in links) {
    boundaries
      ..add(link.start)
      ..add(link.end);
  }
  for (final highlight in highlights) {
    boundaries
      ..add(highlight.start)
      ..add(highlight.end);
  }
  for (final highlight in ttsHighlights) {
    boundaries
      ..add(highlight.start)
      ..add(highlight.end);
  }
  final sorted = boundaries.toList()..sort();
  final children = <InlineSpan>[];
  for (var i = 0; i < sorted.length - 1; i++) {
    final from = sorted[i];
    final to = sorted[i + 1];
    if (to <= from) {
      continue;
    }
    ({int start, int end, String url})? link;
    for (final candidate in links) {
      if (candidate.start <= from && candidate.end >= to) {
        link = candidate;
        break;
      }
    }
    var inRuby = false;
    for (final run in runs) {
      if (run.start <= from && run.end >= to) {
        inRuby = true;
        break;
      }
    }
    var inHighlight = false;
    for (final highlight in highlights) {
      if (highlight.start <= from && highlight.end >= to) {
        inHighlight = true;
        break;
      }
    }
    var inTtsHighlight = false;
    for (final highlight in ttsHighlights) {
      if (highlight.start <= from && highlight.end >= to) {
        inTtsHighlight = true;
        break;
      }
    }
    var segmentStyle = inRuby ? rubyBaseStyle(style) : style;
    if (inHighlight && highlightColor != null) {
      segmentStyle = segmentStyle.copyWith(backgroundColor: highlightColor);
    }
    if (inTtsHighlight && ttsHighlightColor != null) {
      segmentStyle = segmentStyle.copyWith(backgroundColor: ttsHighlightColor);
    }
    if (link != null) {
      final color = linkColor ?? segmentStyle.color;
      segmentStyle = segmentStyle.copyWith(
        color: color,
        decoration: TextDecoration.underline,
        decorationColor: color,
      );
    }
    children.add(
      TextSpan(
        text: text.substring(from, to),
        style: segmentStyle,
        recognizer: link == null || linkRecognizer == null
            ? null
            : linkRecognizer(link.url),
      ),
    );
  }
  return TextSpan(children: children);
}

List<TextSearchRange> _mapSearchRanges(
  List<TextSearchRange>? ranges, {
  required int from,
  required int to,
  required int length,
}) {
  if (ranges == null || ranges.isEmpty) {
    return const <TextSearchRange>[];
  }
  final mapped = <TextSearchRange>[];
  for (final range in ranges) {
    if (range.end <= from || range.start >= to) {
      continue;
    }
    final start = (range.start < from ? 0 : range.start - from)
        .clamp(0, length)
        .toInt();
    final end = (range.end > to ? length : range.end - from)
        .clamp(0, length)
        .toInt();
    if (end > start) {
      mapped.add(TextSearchRange(start: start, end: end));
    }
  }
  return mapped;
}

/// 去掉落单的代理项（数据本身损坏时也会触发同样的 UTF-16 报错）。
String _sanitizeUtf16(String text) {
  final units = text.codeUnits;
  var needsFix = false;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 >= units.length ||
          units[i + 1] < 0xDC00 ||
          units[i + 1] > 0xDFFF) {
        needsFix = true;
        break;
      }
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      needsFix = true;
      break;
    }
  }
  if (!needsFix) {
    return text;
  }
  final buffer = StringBuffer();
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 < units.length && units[i + 1] >= 0xDC00 && units[i + 1] <= 0xDFFF) {
        buffer.writeCharCode(unit);
        buffer.writeCharCode(units[i + 1]);
        i++;
      } else {
        buffer.writeCharCode(0xFFFD);
      }
      continue;
    }
    if (unit >= 0xDC00 && unit <= 0xDFFF) {
      buffer.writeCharCode(0xFFFD);
      continue;
    }
    buffer.writeCharCode(unit);
  }
  return buffer.toString();
}

/// 把起点挪到完整字符边界（落在代理对中间时往前退一格）。
int _alignToCodePoint(String text, int index) {
  final i = index.clamp(0, text.length);
  if (i <= 0 || i >= text.length) {
    return i;
  }
  final unit = text.codeUnitAt(i);
  final isLow = unit >= 0xDC00 && unit <= 0xDFFF;
  if (!isLow) {
    return i;
  }
  return i - 1;
}

/// 把终点挪到完整字符边界（切到代理对中间时把整对包含进来）。
int _alignToCodePointEnd(String text, int index) {
  final i = index.clamp(0, text.length);
  if (i <= 0 || i >= text.length) {
    return i;
  }
  final prev = text.codeUnitAt(i - 1);
  final next = text.codeUnitAt(i);
  final prevIsHigh = prev >= 0xD800 && prev <= 0xDBFF;
  final nextIsLow = next >= 0xDC00 && next <= 0xDFFF;
  if (prevIsHigh && nextIsLow) {
    return (i + 1).clamp(0, text.length);
  }
  return i;
}

int getFirstVisibleCharacterIndex(
  InlineSpan span,
  TextStyle? style,
  double width,
  double topOffset,
) {
  final textPainter = TextPainter(
    text: span,
    textDirection: TextDirection.ltr,
  );
  textPainter.layout(minWidth: 20, maxWidth: width);
  final textPosition = textPainter.getPositionForOffset(Offset(0, topOffset));
  return textPosition.offset;
}

int getArticleCharacterIndex(
  List<ChapterContentElement> elements,
  int elementIndex,
  int elementCharacterIndex,
) {
  var position = 0;
  for (var i = 0; i < elementIndex; i++) {
    final e = elements[i];
    if (e is TextContent) {
      position = position + e.text.length;
    }
  }
  return position + elementCharacterIndex;
}

/// 元素内第 [characterIndex] 个字符相对元素顶部的像素偏移（取负值，
/// 供 `ScrollablePositionedList.jumpTo(alignment:)` 把该字符顶到屏幕顶端）。
double getTextElementTopOffset(
  InlineSpan span,
  TextStyle? style,
  double width,
  int characterIndex,
) {
  if (characterIndex <= 0) {
    return 0.0;
  }
  final textPainter = TextPainter(
    text: span,
    textDirection: TextDirection.ltr,
  );
  textPainter.layout(minWidth: 20, maxWidth: width);
  final length = span.toPlainText().length;
  final caret = characterIndex.clamp(0, length);
  final dy = textPainter
      .getOffsetForCaret(TextPosition(offset: caret), Rect.zero)
      .dy;
  return -dy;
}
