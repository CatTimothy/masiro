import 'package:flutter/material.dart';
import 'package:masiro/misc/render.dart';

/// 正文文字：带注音（ruby）时在原文上方叠一层小字标注。
///
/// 标注**不参与排版**（不进 TextSpan、不改行高），所以：
/// - 与网页一致：标注压在被注音文字的正上方；
/// - 分页量高、位置反算、实际渲染仍然完全一致，不会因为注音漂移。
class RubyText extends StatelessWidget {
  final InlineSpan span;

  /// 注音区间（相对 [span] 的纯文字下标）。
  final List<RubyRun> rubies;

  final TextStyle noteStyle;

  const RubyText({
    super.key,
    required this.span,
    required this.rubies,
    required this.noteStyle,
  });

  @override
  Widget build(BuildContext context) {
    final text = Text.rich(span);
    if (rubies.isEmpty) {
      return text;
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            text,
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _RubyPainter(
                    span: span,
                    rubies: rubies,
                    noteStyle: noteStyle,
                    // 与 Text 使用同一个换行宽度，标注才能压在正确的字上。
                    width: constraints.maxWidth,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RubyPainter extends CustomPainter {
  final InlineSpan span;
  final List<RubyRun> rubies;
  final TextStyle noteStyle;
  final double width;

  const _RubyPainter({
    required this.span,
    required this.rubies,
    required this.noteStyle,
    required this.width,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final maxWidth = width.isFinite && width > 0 ? width : size.width;
    if (maxWidth <= 0 || rubies.isEmpty) {
      return;
    }
    final layout = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    for (final run in rubies) {
      final boxes = layout.getBoxesForSelection(
        TextSelection(baseOffset: run.start, extentOffset: run.end),
      );
      if (boxes.isEmpty) {
        continue;
      }
      final note = TextPainter(
        text: TextSpan(text: run.note, style: noteStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      for (final box in boxes) {
        final dx = box.left + (box.right - box.left - note.width) / 2;
        final dy = box.top - note.height + 2;
        note.paint(canvas, Offset(dx, dy));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RubyPainter oldDelegate) => true;
}
