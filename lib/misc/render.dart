import 'package:equatable/equatable.dart';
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

/// 注音（ruby）标注文字的样式：比正文小一号，行高收紧。
TextStyle rubyNoteStyle(TextStyle base) => base.copyWith(
      fontSize: (base.fontSize ?? 16) * 0.7,
      height: 1,
    );

/// 被注音的那几个字：行高单独加高一点，**只有这一行**变高（Flutter 的行高
/// 取该行所有 span 的最大值），给文字上方的标注留出空间。
///
/// 分页量高与实际渲染都用同一个 span，所以不会造成位置漂移。
TextStyle rubyBaseStyle(TextStyle base) => base.copyWith(
      // 只给「被注音的那几个字」加一点行高：多出来的空间按比例落在文字上方，
      // 给标注让位；下面的行不受影响（比例分配，不是均分）。
      height: (base.height ?? 1.45) + 0.5,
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
  final runs = rubyRunsFor(element, start: from, end: to);
  if (runs.isEmpty) {
    return TextSpan(text: text, style: style);
  }
  // 只把被注音的文字换成更高行高的 span → 只有这一行变高。
  final children = <InlineSpan>[];
  var cursor = 0;
  for (final run in runs) {
    if (run.start > cursor) {
      children.add(
        TextSpan(text: text.substring(cursor, run.start), style: style),
      );
    }
    // 只让「注音第一个字」所在的那一行变高（行高取行内最大值），
    // 被注音文字跨行时，第二行不会再被撑开。
    children.add(
      TextSpan(
        text: text.substring(run.start, run.start + 1),
        style: rubyBaseStyle(style),
      ),
    );
    if (run.end > run.start + 1) {
      children.add(
        TextSpan(text: text.substring(run.start + 1, run.end), style: style),
      );
    }
    cursor = run.end;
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
