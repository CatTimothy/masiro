import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';

/// 纯空白文本元素（正文源码里的换行、缩进、空行）。
///
/// HTML 里这类空白在浏览器中会被折叠、不占高度；阅读器也必须一致地忽略，
/// 否则上下模式会凭空多出一大段空行，而左右模式（分页器）本来就跳过它们。
bool isBlankTextElement(ChapterContentElement element) =>
    element is TextContent && element.text.trim().isEmpty;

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
