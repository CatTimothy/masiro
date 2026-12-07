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

/// 阅读器里某个内容元素实际使用的文字样式（标题块用标题字号，其余用正文字号）。
TextStyle chapterElementStyle(TextStyle base, ChapterContentElement element) {
  return element is HeadingContent
      ? chapterHeadingStyle(base, element.level)
      : base;
}

int getFirstVisibleCharacterIndex(
  String text,
  TextStyle? style,
  double width,
  double topOffset,
) {
  final textPainter = TextPainter(
    text: TextSpan(text: text, style: style),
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

double getTextElementTopOffset(
  String text,
  TextStyle? style,
  double width,
  int characterIndex,
) {
  if (characterIndex <= 0) {
    return 0.0;
  }
  var invisibleText = text.substring(0, characterIndex);
  final lastCharacter = invisibleText[invisibleText.length - 1];
  if (lastCharacter == '\n') {
    invisibleText = text.substring(0, characterIndex - 1);
  }
  final textPainter = TextPainter(
    text: TextSpan(text: invisibleText, style: style),
    textDirection: TextDirection.ltr,
  );
  textPainter.layout(minWidth: 20, maxWidth: width);
  return -textPainter.height;
}
