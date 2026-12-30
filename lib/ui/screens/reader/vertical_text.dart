import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:masiro/misc/render.dart';

/// 汉字字面中心在基线上方的高度（字号的倍数）。
const double _emCenter = 0.38;

/// 句读的直排字形（靠右上）。
///
/// 不用字体的 `vert` 特性：部分字体的对应关系是错的，会画成别的字。
const Map<String, String> _verticalForms = {
  '，': '\uFE10',
  '、': '\uFE11',
  '。': '\uFE12',
};

/// 直排时是否保持正立。
///
/// 汉字、假名、句读、全角字母与表情正立；括号、破折号、省略号、长音符和
/// 西文跟着整列转 90°，正好就是它们的直排写法。
bool isUprightInVertical(int rune) {
  // 〈〉《》「」『』【】〔〕〖〗〘〙〚〛、〜 与 〝〞〟
  if ((rune >= 0x3008 && rune <= 0x3011) ||
      (rune >= 0x3014 && rune <= 0x301F) ||
      rune == 0x3030 ||
      rune == 0x30A0 ||
      rune == 0x30FC) {
    return false;
  }
  // 全角：括号、冒号分号、等号、方括号、下划线、花括号、波浪线等。
  if (rune >= 0xFF00 && rune <= 0xFFEF) {
    return !(rune == 0xFF08 ||
        rune == 0xFF09 ||
        rune == 0xFF0D ||
        (rune >= 0xFF1A && rune <= 0xFF1E) ||
        rune == 0xFF3B ||
        rune == 0xFF3D ||
        rune == 0xFF3F ||
        (rune >= 0xFF5B && rune <= 0xFF60) ||
        rune == 0xFF62 ||
        rune == 0xFF63 ||
        rune == 0xFFE3);
  }
  return (rune >= 0x1100 && rune <= 0x11FF) ||
      (rune >= 0x2460 && rune <= 0x24FF) ||
      (rune >= 0x25A0 && rune <= 0x27BF) ||
      (rune >= 0x2E80 && rune <= 0xA4CF) ||
      (rune >= 0xAC00 && rune <= 0xD7FF) ||
      (rune >= 0xF900 && rune <= 0xFAFF) ||
      rune >= 0x1F000;
}

/// 直排文字，要放在 `RotatedBox(quarterTurns: 1)` 里使用。
///
/// 换行、点击、高亮都由普通横排文字负责，整块转 90° 后行就成了从右往左的列；
/// 这里只把需要正立的字转回来画。分页因此可以沿用横排的量法，只是宽高互换。
class VerticalText extends StatelessWidget {
  const VerticalText({super.key, required this.span, this.rubies = const []});

  final TextSpan span;

  /// 注音区间（相对 [span] 的纯文字下标），画在列的右侧。
  final List<RubyRun> rubies;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    final glyphs = <_Glyph>[];
    var offset = 0;

    // 正立的字在底层文字里设为透明，只保留占位和背景色。
    TextSpan visit(TextSpan source, TextStyle inherited) {
      final style = inherited.merge(source.style);
      final parts = <InlineSpan>[];
      final text = source.text ?? '';
      final buffer = StringBuffer();
      bool? upright;
      void flush() {
        if (buffer.isEmpty) {
          return;
        }
        parts.add(
          TextSpan(
            text: buffer.toString(),
            style: upright ?? false
                ? const TextStyle(color: Colors.transparent)
                : null,
            recognizer: source.recognizer,
          ),
        );
        buffer.clear();
      }

      for (final char in text.characters) {
        final isUpright = isUprightInVertical(char.runes.first);
        if (isUpright != upright) {
          flush();
          upright = isUpright;
        }
        buffer.write(char);
        if (isUpright && char.trim().isNotEmpty) {
          glyphs.add(_Glyph(offset, char, style));
        }
        offset += char.length;
      }
      flush();
      for (final child in source.children ?? const <InlineSpan>[]) {
        if (child is TextSpan) {
          parts.add(visit(child, style));
        }
      }
      return TextSpan(style: source.style, children: parts);
    }

    final hidden = visit(span, base);
    return _VerticalGlyphs(
      glyphs: glyphs,
      rubies: rubies,
      locale: Localizations.maybeLocaleOf(context),
      child: Text.rich(hidden),
    );
  }
}

class _Glyph {
  const _Glyph(this.offset, this.text, this.style);

  final int offset;
  final String text;
  final TextStyle style;
}

class _VerticalGlyphs extends SingleChildRenderObjectWidget {
  const _VerticalGlyphs({
    required this.glyphs,
    required this.rubies,
    required this.locale,
    required super.child,
  });

  final List<_Glyph> glyphs;
  final List<RubyRun> rubies;
  final Locale? locale;

  @override
  _RenderVerticalGlyphs createRenderObject(BuildContext context) =>
      _RenderVerticalGlyphs(glyphs, rubies, locale);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVerticalGlyphs renderObject,
  ) =>
      renderObject.update(glyphs, rubies, locale);
}

class _RenderVerticalGlyphs extends RenderProxyBox {
  _RenderVerticalGlyphs(this._glyphs, this._rubies, this._locale);

  List<_Glyph> _glyphs;
  List<RubyRun> _rubies;
  Locale? _locale;

  /// 排好的字形与它的中心；重新布局后失效。
  List<({TextPainter painter, Offset center, double em, bool upright})>? _items;

  /// 同一个字同一种样式只排一次。
  final Map<(String, TextStyle), TextPainter> _painters = {};

  void update(List<_Glyph> glyphs, List<RubyRun> rubies, Locale? locale) {
    _glyphs = glyphs;
    _rubies = rubies;
    _locale = locale;
    _clear();
    markNeedsPaint();
  }

  void _clear() {
    _items = null;
    for (final painter in _painters.values) {
      painter.dispose();
    }
    _painters.clear();
  }

  @override
  void performLayout() {
    super.performLayout();
    _clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  TextPainter _painterFor(String text, TextStyle style) =>
      _painters.putIfAbsent(
        (text, style),
        () => TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          locale: _locale,
        )..layout(),
      );

  RenderParagraph? _paragraph() {
    RenderParagraph? found;
    void visit(RenderObject object) {
      if (found != null) {
        return;
      }
      if (object is RenderParagraph) {
        found = object;
      } else {
        object.visitChildren(visit);
      }
    }

    visitChildren(visit);
    return found;
  }

  void _layoutGlyphs() {
    final items =
        <({TextPainter painter, Offset center, double em, bool upright})>[];
    _items = items;
    final paragraph = _paragraph();
    if (paragraph == null) {
      return;
    }
    // 与底层文字用同一套参数再排一次，才拿得到每行的基线。
    final layout = TextPainter(
      text: paragraph.text,
      textAlign: paragraph.textAlign,
      textDirection: paragraph.textDirection,
      textScaler: paragraph.textScaler,
      strutStyle: paragraph.strutStyle,
      textWidthBasis: paragraph.textWidthBasis,
      textHeightBehavior: paragraph.textHeightBehavior,
      locale: paragraph.locale,
    )..layout(maxWidth: paragraph.constraints.maxWidth);
    final lines = layout.computeLineMetrics();

    double? baselineAt(double y) {
      var bottom = 0.0;
      for (final line in lines) {
        bottom += line.height;
        if (y < bottom) {
          return line.baseline;
        }
      }
      return lines.lastOrNull?.baseline;
    }

    ({double left, double right, double baseline})? cell(int start, int end) {
      final boxes = layout.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
      );
      if (boxes.isEmpty) {
        return null;
      }
      final box = boxes.first;
      final baseline = baselineAt((box.top + box.bottom) / 2);
      return baseline == null
          ? null
          : (left: box.left, right: box.right, baseline: baseline);
    }

    for (final glyph in _glyphs) {
      final box = cell(glyph.offset, glyph.offset + glyph.text.length);
      if (box == null) {
        continue;
      }
      final em = glyph.style.fontSize ?? 16;
      items.add(
        (
          painter: _painterFor(
            _verticalForms[glyph.text] ?? glyph.text,
            glyph.style.copyWith(
              backgroundColor: Colors.transparent,
              decoration: TextDecoration.none,
            ),
          ),
          center: Offset(
            (box.left + box.right) / 2,
            box.baseline - em * _emCenter,
          ),
          em: em,
          upright: true,
        ),
      );
    }

    // 每列已画注音的末端，避免相邻注音叠在一起。
    final noteEnds = <double, double>{};
    for (final ruby in _rubies) {
      final box = cell(ruby.start, ruby.end);
      if (box == null || ruby.note.isEmpty) {
        continue;
      }
      final baseStyle = _styleAt(ruby.start);
      final baseSize = baseStyle.fontSize ?? 16;
      final noteStyle = rubyNoteStyle(baseStyle).copyWith(
        backgroundColor: Colors.transparent,
        decoration: TextDecoration.none,
      );
      final em = noteStyle.fontSize!;
      final chars = ruby.note.characters.toList();
      final upright =
          chars.every((char) => isUprightInVertical(char.runes.first));
      final whole = upright ? null : _painterFor(ruby.note, noteStyle);
      final length = whole?.width ?? em * chars.length;
      var x = (box.left + box.right - length) / 2;
      x = x.clamp(
        0.0,
        (layout.maxIntrinsicWidth.clamp(0.0, size.width) - length)
            .clamp(0.0, size.width),
      );
      final previous = noteEnds[box.baseline];
      if (previous != null && x < previous + 2) {
        x = previous + 2;
      }
      noteEnds[box.baseline] = x + length;
      final y = box.baseline - baseSize * 0.95 - em / 2;
      if (whole != null) {
        items.add(
          (
            painter: whole,
            center: Offset(x + length / 2, y),
            em: em,
            upright: false,
          ),
        );
        continue;
      }
      for (var i = 0; i < chars.length; i++) {
        items.add(
          (
            painter: _painterFor(chars[i], noteStyle),
            center: Offset(x + em * (i + 0.5), y),
            em: em,
            upright: true,
          ),
        );
      }
    }
    layout.dispose();
  }

  TextStyle _styleAt(int offset) {
    var style = const TextStyle();
    for (final glyph in _glyphs) {
      if (glyph.offset > offset && style.fontSize != null) {
        break;
      }
      style = glyph.style;
    }
    return style;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (_items == null) {
      _layoutGlyphs();
    }
    final canvas = context.canvas;
    for (final item in _items!) {
      final baseline = item.painter
          .computeDistanceToActualBaseline(TextBaseline.alphabetic);
      canvas
        ..save()
        ..translate(offset.dx + item.center.dx, offset.dy + item.center.dy);
      if (item.upright) {
        canvas.rotate(-1.5707963267948966);
      }
      item.painter.paint(
        canvas,
        Offset(-item.painter.width / 2, item.em * _emCenter - baseline),
      );
      canvas.restore();
    }
  }
}
