import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';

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

/// 行内注音（ruby）标注文字的字号：比正文小一号。
TextStyle rubyNoteStyle(TextStyle base) =>
    base.copyWith(fontSize: (base.fontSize ?? 16) * 0.7);

/// 把一个内容元素转成「渲染与量高共用」的 [TextSpan]。
///
/// 分页量高、位置反推、实际渲染都用它，三者才能一致：
/// - 标题块整段用标题字号；
/// - 注音标注（[RubyNote]）用小一号字；
/// - [start]/[end] 用于分页片段：只渲染区间内的字符，注音区间按裁剪后的位置重算。
TextSpan chapterTextSpan(
  ChapterContentElement element,
  TextStyle style, {
  int? start,
  int? end,
}) {
  if (element is HeadingContent) {
    return TextSpan(
      text: element.text,
      style: chapterHeadingStyle(style, element.level),
    );
  }
  if (element is! TextContent) {
    return const TextSpan(text: '');
  }
  final from = (start ?? 0).clamp(0, element.text.length);
  final to = (end ?? element.text.length).clamp(from, element.text.length);
  final text = element.text.substring(from, to);
  if (element.notes.isEmpty) {
    return TextSpan(text: text, style: style);
  }
  final children = <InlineSpan>[];
  var cursor = 0;
  for (final note in element.notes) {
    final noteStart = (note.start - from).clamp(0, text.length);
    final noteEnd = (note.end - from).clamp(noteStart, text.length);
    if (noteEnd <= 0 || noteStart >= text.length) {
      continue;
    }
    if (noteStart > cursor) {
      children.add(
        TextSpan(text: text.substring(cursor, noteStart), style: style),
      );
    }
    children.add(
      TextSpan(
        text: text.substring(noteStart, noteEnd),
        style: rubyNoteStyle(style),
      ),
    );
    cursor = noteEnd;
  }
  if (children.isEmpty) {
    return TextSpan(text: text, style: style);
  }
  if (cursor < text.length) {
    children.add(TextSpan(text: text.substring(cursor), style: style));
  }
  return TextSpan(children: children);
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
