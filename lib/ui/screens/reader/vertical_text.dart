import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:masiro/misc/render.dart';

/// 汉字字面中心在基线上方的高度（字号的倍数）。
const double _emCenter = 0.38;

/// 句读的直排字形，只在量出笔迹位置之前临时使用。
///
/// 不用字体的 `vert` 特性：部分字体的对应关系是错的，会画成别的字。
const Map<String, String> _verticalForms = {
  '，': '\uFE10',
  '、': '\uFE11',
  '。': '\uFE12',
  '；': '\uFE14',
};

/// 正立、按笔迹位置单独摆放的标点：笔迹落在字格正中。
const _uprightMarks = {'，', '、', '。', '．', '；', '：', '！', '？'};

/// 跟着列转、但笔迹要落在列正中的标点。西文字体把它们画在基线附近，
/// 直接转 90° 会偏到列的左侧。
const _centeredMarks = {'…', '‥', '—', '―', '–', '─', '·', '•', '・', '～', '~'};

enum _GlyphKind {
  /// 正立的字，连续的合成一列画。
  upright,

  /// 跟着列转的字。
  sideways,

  /// 并排放进一格的两位数。
  sideBySide,

  /// [_uprightMarks]
  uprightMark,

  /// [_centeredMarks]
  centeredMark;

  static _GlyphKind of(String char) {
    if (_uprightMarks.contains(char)) {
      return uprightMark;
    }
    if (_centeredMarks.contains(char)) {
      return centeredMark;
    }
    return isUprightInVertical(char.runes.first) ? upright : sideways;
  }
}

/// 标点的笔迹在字体里的实际位置。
///
/// 同一个标点在各字体里的位置差别很大（简体靠左下、繁体居中、西文贴基线），
/// 字体又没有接口可查，所以每种字体画一次、量出来后缓存。
class _MarkInk {
  static final _cache = <Object, Offset?>{};
  static final _pending = <Object, Future<void>>{};

  static Object _key(String char, TextStyle style, Locale? locale) => (
        char,
        style.fontFamily,
        style.fontFamilyFallback?.join(','),
        style.fontWeight,
        style.fontStyle,
        locale,
      );

  /// 笔迹中心相对「文字左端、基线」的位置（字号的倍数）；还没量好时返回
  /// null，并在量好后调用 [onReady]。
  static Offset? centerOf(
    String char,
    TextStyle style,
    Locale? locale,
    VoidCallback onReady,
  ) {
    final key = _key(char, style, locale);
    if (_cache.containsKey(key)) {
      return _cache[key];
    }
    final pending = _pending[key] ??= _measureInto(key, char, style, locale);
    unawaited(pending.whenComplete(onReady));
    return null;
  }

  static Future<void> _measureInto(
    Object key,
    String char,
    TextStyle style,
    Locale? locale,
  ) async {
    Offset? center;
    try {
      center = await _measure(char, style, locale);
    } catch (error) {
      // 量不出来就一直用后备画法。
      debugPrint('measure punctuation failed: $error');
    }
    _cache[key] = center;
    unawaited(_pending.remove(key));
  }

  static Future<Offset?> _measure(
    String char,
    TextStyle style,
    Locale? locale,
  ) async {
    const em = 64.0;
    const side = 192;
    const origin = 64.0;
    final painter = TextPainter(
      text: TextSpan(
        text: char,
        style: TextStyle(
          fontSize: em,
          height: 1,
          color: Colors.black,
          fontFamily: style.fontFamily,
          fontFamilyFallback: style.fontFamilyFallback,
          fontWeight: style.fontWeight,
          fontStyle: style.fontStyle,
        ),
      ),
      textDirection: TextDirection.ltr,
      locale: locale,
    )..layout();
    final baseline =
        painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final recorder = ui.PictureRecorder();
    painter
      ..paint(Canvas(recorder), Offset(origin, origin * 2 - baseline))
      ..dispose();
    final picture = recorder.endRecording();
    final image = await picture.toImage(side, side);
    picture.dispose();
    final data = await image.toByteData();
    image.dispose();
    if (data == null) {
      return null;
    }
    var left = side, right = -1, top = side, bottom = -1;
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        if (data.getUint8((y * side + x) * 4 + 3) < 64) {
          continue;
        }
        left = x < left ? x : left;
        right = x > right ? x : right;
        top = y < top ? y : top;
        bottom = y;
      }
    }
    if (right < 0) {
      return null;
    }
    return Offset(
      ((left + right + 1) / 2 - origin) / em,
      ((top + bottom + 1) / 2 - origin * 2) / em,
    );
  }
}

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
  // 全角：括号、等号、方括号、下划线、花括号、波浪线等。
  if (rune >= 0xFF00 && rune <= 0xFFEF) {
    return !(rune == 0xFF08 ||
        rune == 0xFF09 ||
        rune == 0xFF0D ||
        (rune >= 0xFF1C && rune <= 0xFF1E) ||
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
  const VerticalText({
    super.key,
    required this.span,
    this.rubies = const [],
    this.mirrored = false,
  });

  final TextSpan span;

  /// 注音区间（相对 [span] 的纯文字下标），画在列的右侧。
  final List<RubyRun> rubies;

  /// 外层在旋转之后又做了左右镜像，列从左往右排。
  ///
  /// 点击和高亮随镜像自动对应；字形要翻回来画，所以底层文字全部透明，
  /// 括号、西文等跟着列转的字也由这里画。
  final bool mirrored;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    final glyphs = <_Glyph>[];
    var offset = 0;
    final pairs = {
      for (final range in sideBySideRanges(span.toPlainText())) range.start,
    };

    // 正立的字在底层文字里设为透明，只保留占位和背景色。
    TextSpan visit(TextSpan source, TextStyle inherited) {
      final style = inherited.merge(source.style);
      final parts = <InlineSpan>[];
      final text = source.text ?? '';
      final buffer = StringBuffer();
      bool? hidden;
      void flush() {
        if (buffer.isEmpty) {
          return;
        }
        parts.add(
          TextSpan(
            text: buffer.toString(),
            style: hidden ?? false
                ? const TextStyle(color: Colors.transparent)
                : null,
            recognizer: source.recognizer,
          ),
        );
        buffer.clear();
      }

      final chars = text.characters.toList();
      for (var i = 0; i < chars.length; i++) {
        var char = chars[i];
        var kind = _GlyphKind.of(char);
        // 被高亮等拆到两段里的两位数不合并。
        if (pairs.contains(offset) && i + 1 < chars.length) {
          char += chars[++i];
          kind = _GlyphKind.sideBySide;
        }
        final drawn = mirrored || kind != _GlyphKind.sideways;
        if (drawn != hidden) {
          flush();
          hidden = drawn;
        }
        buffer.write(char);
        if (drawn && char.trim().isNotEmpty) {
          glyphs.add(_Glyph(offset, char, style, kind));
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
      mirrored: mirrored,
      locale: Localizations.maybeLocaleOf(context),
      // 可以选字时，鼠标指针也跟着转成直排的 I。
      child: DefaultSelectionStyle.merge(
        mouseCursor: SystemMouseCursors.verticalText,
        child: Text.rich(hidden),
      ),
    );
  }
}

class _Glyph {
  const _Glyph(this.offset, this.text, this.style, this.kind);

  final int offset;
  final String text;
  final TextStyle style;
  final _GlyphKind kind;

  bool get upright =>
      kind == _GlyphKind.upright ||
      kind == _GlyphKind.uprightMark ||
      kind == _GlyphKind.sideBySide;

  int get end => offset + text.length;
}

/// 一次画完的一段：正立的一列字，或跟着列转的一段字、一整条注音。
class _GlyphRun {
  _GlyphRun(
    this.painter,
    this.center,
    this.em, {
    required this.upright,
    this.scaleX = 1,
    Offset? shift,
  }) : origin = Offset(
          shift?.dx ?? -painter.width / 2,
          (shift?.dy ?? em * _emCenter) -
              painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        );

  final TextPainter painter;

  /// 正立时是第一个字的中心，否则是整段的中心。
  final Offset center;
  final double em;
  final bool upright;

  /// 横向压缩，两位数太宽时用。
  final double scaleX;

  /// 相对 [center] 的绘制位置；构造时的 `shift` 是文字左端、基线的位置。
  final Offset origin;
}

class _VerticalGlyphs extends SingleChildRenderObjectWidget {
  const _VerticalGlyphs({
    required this.glyphs,
    required this.rubies,
    required this.mirrored,
    required this.locale,
    required super.child,
  });

  final List<_Glyph> glyphs;
  final List<RubyRun> rubies;
  final bool mirrored;
  final Locale? locale;

  @override
  _RenderVerticalGlyphs createRenderObject(BuildContext context) =>
      _RenderVerticalGlyphs(glyphs, rubies, mirrored, locale);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVerticalGlyphs renderObject,
  ) =>
      renderObject.update(glyphs, rubies, mirrored, locale);
}

class _RenderVerticalGlyphs extends RenderProxyBox {
  _RenderVerticalGlyphs(
    this._glyphs,
    this._rubies,
    this._mirrored,
    this._locale,
  );

  List<_Glyph> _glyphs;
  List<RubyRun> _rubies;
  bool _mirrored;
  Locale? _locale;

  /// 排好的字形与它的中心；重新布局后失效。
  ///
  /// 一列里连续的正立字合成一段（每字一行）一次画完：逐字旋转绘制的话，
  /// 一页有几百次，翻页时会掉帧。
  List<_GlyphRun>? _items;

  void update(
    List<_Glyph> glyphs,
    List<RubyRun> rubies,
    bool mirrored,
    Locale? locale,
  ) {
    _glyphs = glyphs;
    _rubies = rubies;
    _mirrored = mirrored;
    _locale = locale;
    _clear();
    markNeedsPaint();
  }

  void _clear() {
    for (final item in _items ?? const <_GlyphRun>[]) {
      item.painter.dispose();
    }
    _items = null;
  }

  @override
  void performLayout() {
    super.performLayout();
    _clear();
    // 现在就排好，不留到第一次绘制：预先准备的页面在翻页动画开始时才会画。
    _layoutGlyphs();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  Offset? _inkCenter(_Glyph glyph) => _MarkInk.centerOf(
        glyph.text,
        glyph.style,
        _locale,
        () {
          if (attached) {
            _clear();
            markNeedsPaint();
          }
        },
      );

  /// 把 [chars] 从上往下排成一列，相邻两字相距 [pitch]。
  _GlyphRun _column(
    List<String> chars,
    TextStyle style,
    Offset firstCenter,
    double pitch,
  ) {
    final em = style.fontSize ?? 16;
    final painter = TextPainter(
      text: TextSpan(
        text: chars.map((char) => _verticalForms[char] ?? char).join('\n'),
        style: style.copyWith(
          backgroundColor: Colors.transparent,
          decoration: TextDecoration.none,
          letterSpacing: 0,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      locale: _locale,
      // 强制行高等于字距，后备字体的字也不会把列撑歪。
      strutStyle: StrutStyle(
        fontFamily: style.fontFamily,
        fontFamilyFallback: style.fontFamilyFallback,
        fontSize: em,
        height: pitch / em,
        forceStrutHeight: true,
      ),
    )..layout();
    return _GlyphRun(painter, firstCenter, em, upright: true);
  }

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
    final items = <_GlyphRun>[];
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

    void addRun(List<_Glyph> run) {
      final first = cell(run.first.offset, run.first.end);
      if (first == null) {
        return;
      }
      final kind = run.first.kind;
      if (kind == _GlyphKind.sideBySide) {
        final style = run.first.style;
        final em = style.fontSize ?? 16;
        final painter = TextPainter(
          text: TextSpan(
            text: run.first.text,
            style: style.copyWith(
              backgroundColor: Colors.transparent,
              decoration: TextDecoration.none,
              letterSpacing: 0,
            ),
          ),
          textDirection: TextDirection.ltr,
          locale: _locale,
        )..layout();
        items.add(
          _GlyphRun(
            painter,
            Offset(
              (first.left + first.right) / 2,
              first.baseline - em * _emCenter,
            ),
            em,
            upright: true,
            scaleX: math.min(1, em * 1.2 / painter.width),
          ),
        );
        return;
      }
      final ink = kind == _GlyphKind.uprightMark ||
              kind == _GlyphKind.centeredMark
          ? _inkCenter(run.first)
          : null;
      if (kind == _GlyphKind.uprightMark && ink != null) {
        final style = run.first.style;
        final em = style.fontSize ?? 16;
        items.add(
          _GlyphRun(
            TextPainter(
              text: TextSpan(
                text: run.first.text,
                style: style.copyWith(
                  backgroundColor: Colors.transparent,
                  decoration: TextDecoration.none,
                  letterSpacing: 0,
                ),
              ),
              textDirection: TextDirection.ltr,
              locale: _locale,
            )..layout(),
            Offset(
              (first.left + first.right) / 2,
              first.baseline - em * _emCenter,
            ),
            em,
            upright: true,
            shift: -ink * em,
          ),
        );
        return;
      }
      if (!run.first.upright) {
        // 跟着列转的字整段画，保留字体自己的字距。
        final style = run.first.style;
        final painter = TextPainter(
          text: TextSpan(
            text: run.map((glyph) => glyph.text).join(),
            style: style.copyWith(backgroundColor: Colors.transparent),
          ),
          textDirection: TextDirection.ltr,
          textScaler: paragraph.textScaler,
          locale: _locale,
        )..layout();
        final em = style.fontSize ?? 16;
        items.add(
          _GlyphRun(
            painter,
            Offset(
              first.left + painter.width / 2,
              first.baseline - em * _emCenter,
            ),
            em,
            upright: false,
            shift: ink == null ? null : Offset(-painter.width / 2, -ink.dy * em),
          ),
        );
        return;
      }
      final pitch = first.right - first.left;
      final last =
          run.length == 1 ? first : cell(run.last.offset, run.last.end);
      final span = (run.length - 1) * pitch;
      if (run.length > 1 &&
          (last == null ||
              pitch <= 0 ||
              (last.left - first.left - span).abs() > 0.5)) {
        // 字宽不一（如表情）：逐字定位。
        for (final glyph in run) {
          addRun([glyph]);
        }
        return;
      }
      final em = run.first.style.fontSize ?? 16;
      items.add(
        _column(
          [for (final glyph in run) glyph.text],
          run.first.style,
          Offset(
            (first.left + first.right) / 2,
            first.baseline - em * _emCenter,
          ),
          pitch > 0 ? pitch : em,
        ),
      );
    }

    // 同一行、同一样式、中间没有断开的字归为一段。
    var run = <_Glyph>[];
    var lineEnd = -1;
    for (final glyph in _glyphs) {
      if (run.isNotEmpty &&
          (glyph.offset >= lineEnd ||
              glyph.offset != run.last.end ||
              glyph.kind != run.last.kind ||
              glyph.kind == _GlyphKind.uprightMark ||
              glyph.kind == _GlyphKind.sideBySide ||
              (glyph.kind == _GlyphKind.centeredMark &&
                  glyph.text != run.last.text) ||
              glyph.style != run.last.style)) {
        addRun(run);
        run = [];
      }
      if (glyph.offset >= lineEnd) {
        lineEnd =
            layout.getLineBoundary(TextPosition(offset: glyph.offset)).end;
      }
      run.add(glyph);
    }
    if (run.isNotEmpty) {
      addRun(run);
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
      final whole = upright
          ? null
          : (TextPainter(
              text: TextSpan(text: ruby.note, style: noteStyle),
              textDirection: TextDirection.ltr,
              locale: _locale,
            )..layout());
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
      // 注音始终在列的右侧；镜像后右侧对应行的下方。
      final above = baseSize * 0.95 + em / 2;
      final y = _mirrored
          ? box.baseline - baseSize * _emCenter * 2 + above
          : box.baseline - above;
      items.add(
        whole != null
            ? _GlyphRun(whole, Offset(x + length / 2, y), em, upright: false)
            : _column(chars, noteStyle, Offset(x + em / 2, y), em),
      );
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
      canvas
        ..save()
        ..translate(offset.dx + item.center.dx, offset.dy + item.center.dy);
      if (_mirrored) {
        // 抵消外层的镜像。
        canvas.scale(1, -1);
      }
      if (item.upright) {
        canvas.rotate(-1.5707963267948966);
      }
      if (item.scaleX != 1) {
        canvas.scale(item.scaleX, 1);
      }
      item.painter.paint(canvas, item.origin);
      canvas.restore();
    }
  }
}
