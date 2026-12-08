import 'package:flutter/material.dart';
import 'package:masiro/misc/render.dart';

/// 正文文字：带注音（ruby）时在原文上方叠一层小字标注。
///
/// 标注本身不进 TextSpan、不占排版空间；只有被注音的那几个字行高略高
/// （见 `rubyBaseStyle`），所以：
/// - 与网页一致：标注压在被注音文字的正上方，只有那一行变高；
/// - 分页量高、位置反算、实际渲染用的是同一套 span，不会漂移。
class RubyText extends StatelessWidget {
  final InlineSpan span;

  /// 注音区间（相对 [span] 的纯文字下标）。
  final List<RubyRun> rubies;

  final TextStyle noteStyle;

  /// 正文字号：用来算标注与被注音文字之间的间距。
  final double baseFontSize;

  const RubyText({
    super.key,
    required this.span,
    required this.rubies,
    required this.noteStyle,
    required this.baseFontSize,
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
                    baseFontSize: baseFontSize,
                    textScaler: MediaQuery.textScalerOf(context),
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
  final double baseFontSize;
  final TextScaler textScaler;

  const _RubyPainter({
    required this.span,
    required this.rubies,
    required this.noteStyle,
    required this.width,
    required this.baseFontSize,
    required this.textScaler,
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
      textScaler: textScaler,
    )..layout(maxWidth: maxWidth);
    final metrics = layout.computeLineMetrics();
    if (metrics.isEmpty) {
      return;
    }
    final lineTops = <double>[];
    var top = 0.0;
    for (final metric in metrics) {
      lineTops.add(top);
      top += metric.height;
    }
    for (final run in rubies) {
      final boxes = layout.getBoxesForSelection(
        TextSelection(baseOffset: run.start, extentOffset: run.end),
      );
      if (boxes.isEmpty) {
        continue;
      }
      // 被注音的文字可能跨行（选区会返回多个盒）：只在第一行画一次，
      // 否则同一个标注会被重复画到每一行上。
      final box = boxes.first;
      final boxWidth = box.right - box.left;
      if (boxWidth <= 0) {
        continue;
      }
      var noteStyleFitted = noteStyle;
      var note = _layoutNote(run.note, noteStyleFitted);
      if (boxWidth > 0 && note.width > boxWidth) {
        // 标注比文字还宽时按比例缩小，避免压到相邻的注音。
        final scale = (boxWidth / note.width).clamp(0.6, 1.0);
        noteStyleFitted = noteStyle.copyWith(
          fontSize: (noteStyle.fontSize ?? baseFontSize * 0.62) * scale,
        );
        note = _layoutNote(run.note, noteStyleFitted);
      }
      final lineIndex = _lineForY(box.top, metrics, lineTops);
      final baseline =
          lineIndex == null ? box.bottom : metrics[lineIndex].baseline;
      final dx = box.left + (boxWidth - note.width) / 2;
      // 标注底边放在基线往上 0.98em：与文字顶留出一点空隙。
      final dy = baseline - baseFontSize * 0.98 - note.height;
      note.paint(canvas, Offset(dx, dy));
    }
  }

  TextPainter _layoutNote(String text, TextStyle style) {
    return TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
  }

  int? _lineForY(
    double y,
    List<LineMetrics> metrics,
    List<double> lineTops,
  ) {
    for (var i = 0; i < metrics.length; i++) {
      if (y >= lineTops[i] - 0.5 && y < lineTops[i] + metrics[i].height) {
        return i;
      }
    }
    return null;
  }

  @override
  bool shouldRepaint(covariant _RubyPainter oldDelegate) => true;
}
