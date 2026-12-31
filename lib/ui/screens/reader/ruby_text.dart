import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/ui/screens/reader/vertical_text.dart';

/// 阅读正文文字：自动把 http(s) URL 变成可点击链接，同时保留注音。
class LinkedRubyText extends StatefulWidget {
  final TextContent element;
  final int elementIndex;
  final TextStyle style;
  final int? start;
  final int? end;
  final List<TextSearchRange>? searchRanges;
  final Color? searchHighlightColor;
  final List<TextSearchRange>? ttsRanges;
  final Color? ttsHighlightColor;

  /// TTS 点句跳读：element 内字符偏移。
  final void Function(int elementIndex, int characterOffset)? onTtsTapPosition;

  const LinkedRubyText({
    super.key,
    required this.element,
    required this.elementIndex,
    required this.style,
    this.start,
    this.end,
    this.searchRanges,
    this.searchHighlightColor,
    this.ttsRanges,
    this.ttsHighlightColor,
    this.onTtsTapPosition,
    this.vertical = false,
    this.mirrored = false,
  });

  /// 指针是否按在链接上。
  static bool ownsPointer(int pointer) =>
      _LinkTapRecognizer._pointer == pointer;

  /// 直排：外层已经转了 90°，这里把汉字转正。
  final bool vertical;

  /// 见 [VerticalText.mirrored]。
  final bool mirrored;

  @override
  State<LinkedRubyText> createState() => _LinkedRubyTextState();
}

/// 记下落在链接上的指针，阅读页据此不把它当成翻页或呼出顶栏的点击。
class _LinkTapRecognizer extends TapGestureRecognizer {
  static int? _pointer;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _pointer = event.pointer;
    super.addAllowedPointer(event);
  }
}

class _LinkedRubyTextState extends State<LinkedRubyText> {
  final Map<String, TapGestureRecognizer> _recognizers = {};

  TapGestureRecognizer _recognizerFor(String url) {
    return _recognizers.putIfAbsent(url, () {
      final recognizer = _LinkTapRecognizer();
      recognizer.onTap = () => openMasiroContentLink(context, url);
      return recognizer;
    });
  }

  @override
  void dispose() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final span = chapterTextSpan(
        widget.element,
        widget.style,
        start: widget.start,
        end: widget.end,
        linkColor: Theme.of(context).colorScheme.primary,
        linkRecognizer: _recognizerFor,
        searchRanges: widget.searchRanges,
        searchHighlightColor: widget.searchHighlightColor,
        ttsRanges: widget.ttsRanges,
        ttsHighlightColor: widget.ttsHighlightColor,
    );
    final rubies = rubyRunsFor(
      widget.element,
      start: widget.start,
      end: widget.end,
    );
    final content = widget.vertical
        ? VerticalText(
            span: span,
            rubies: rubies,
            mirrored: widget.mirrored,
          )
        : RubyText(
            span: span,
            rubies: rubies,
            noteStyle: rubyNoteStyle(widget.style),
            baseFontSize: widget.style.fontSize ?? 16,
          );
    final onTap = widget.onTtsTapPosition;
    if (onTap == null) return content;
    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final painter = TextPainter(
              text: chapterTextSpan(
                widget.element,
                widget.style,
                start: widget.start,
                end: widget.end,
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: null,
            )..layout(maxWidth: constraints.maxWidth);
            final position = painter.getPositionForOffset(details.localPosition);
            final base = widget.start ?? 0;
            final offset = (base + position.offset)
                .clamp(0, widget.element.text.length)
                .toInt();
            painter.dispose();
            onTap(widget.elementIndex, offset);
          },
          child: content,
        );
      },
    );
  }
}

/// 正文文字：带注音（ruby）时在原文上方叠一层小字标注。
///
/// 标注本身不进 TextSpan、不占排版空间，所以：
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
      layout.dispose();
      return;
    }
    // 用「行首字符」定位注音属于哪一行：鸿蒙上 getBoxesForSelection 的
    // top 和行盒偶尔对不上，会把标注画到下一行（压住文字、看起来像吞字）。
    final lineStartChars = <int>[];
    var top = 0.0;
    for (final metric in metrics) {
      lineStartChars.add(
        layout.getPositionForOffset(Offset(0, top + metric.height / 2)).offset,
      );
      top += metric.height;
    }
    // 每行已画标注的右边界：避免同一行相邻注音叠在一起
    final noteRights = <int, double>{};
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
      // 字号统一（不按文字宽度缩放），否则同一段里标注忽大忽小。
      final note = _layoutNote(run.note, noteStyle);
      final lineIndex = _lineForChar(lineStartChars, run.start);
      final baseline = metrics[lineIndex].baseline;
      var dx = box.left + (boxWidth - note.width) / 2;
      // 夹在页面宽度内，避免标注被裁掉
      dx = dx.clamp(0.0, (maxWidth - note.width).clamp(0.0, maxWidth));
      final lastRight = noteRights[lineIndex];
      if (lastRight != null && dx < lastRight + 2) {
        dx = lastRight + 2;
      }
      noteRights[lineIndex] = dx + note.width;
      // 标注底边放在基线往上 0.98em：与文字顶留出一点空隙。
      final dy = baseline - baseFontSize * 0.98 - note.height;
      note.paint(canvas, Offset(dx, dy));
      note.dispose();
    }
    layout.dispose();
  }

  TextPainter _layoutNote(String text, TextStyle style) {
    return TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
  }

  int _lineForChar(List<int> lineStartChars, int charIndex) {
    var index = 0;
    for (var i = 0; i < lineStartChars.length; i++) {
      if (lineStartChars[i] <= charIndex) {
        index = i;
      } else {
        break;
      }
    }
    return index;
  }

  @override
  bool shouldRepaint(covariant _RubyPainter oldDelegate) =>
      oldDelegate.span != span ||
      !listEquals(oldDelegate.rubies, rubies) ||
      oldDelegate.noteStyle != noteStyle ||
      oldDelegate.width != width ||
      oldDelegate.baseFontSize != baseFontSize ||
      oldDelegate.textScaler != textScaler;
}
