import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 无动画翻动时响应的输入设备；鼠标拖动留给文字选择。
const Set<PointerDeviceKind> stepDragDevices = {
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
  PointerDeviceKind.trackpad,
  PointerDeviceKind.unknown,
};

/// 手指位移超过这个距离才算一次翻动。
const double stepDragThreshold = 24;

/// 视口内的一行文字或一张图片（坐标相对视口顶端）。
@immutable
class LineBox {
  const LineBox(this.top, this.bottom, {this.isText = true, this.blockTop});

  final double top;
  final double bottom;
  final bool isText;

  /// 所在段落的顶边；不按段落断开时为 `null`。
  final double? blockTop;
}

const double _epsilon = 1;

/// 段落被切断时，若它从屏幕这个比例以下才开始，就整段留到下一屏；
/// 更早开始的长段落按行断开，避免留下大片空白。
const double _paragraphRatio = 0.6;

/// 这一屏的断点：被切断的 [line] 所在段落的开头，或这一行本身。
double _breakTop(LineBox line, double viewport) {
  final blockTop = line.blockTop;
  return blockTop != null && blockTop >= viewport * _paragraphRatio
      ? blockTop
      : line.top;
}

/// 单屏放不下的图片每次翻动的比例，留一点重叠方便衔接。
const double _tallStep = 0.9;

/// 翻一屏要滚动的像素（向下为正）；`null` 表示该方向没有更多内容行。
///
/// 往后翻：把第一行「没显示完整」的内容移到顶端；往前翻：让当前顶端那一行
/// 正好落到屏幕外。两个方向的落点都在行首，不会把字切成两半；
/// 离段落开头不远时改为落在段首。
double? stepScrollDelta(
  List<LineBox> lines,
  double viewport, {
  required bool next,
}) {
  if (next) {
    double? target;
    for (final line in lines) {
      if (line.bottom <= viewport + _epsilon) {
        continue;
      }
      if (line.top <= _epsilon) {
        // 比一屏还高的图片：分几次看完。
        final step = viewport * _tallStep;
        return line.bottom < step ? line.bottom : step;
      }
      final top = _breakTop(line, viewport);
      if (target == null || top < target) {
        target = top;
      }
    }
    return target;
  }

  // 下一屏的起点：顶端第一行；它若被切到一半，就从它的底边算起。
  double? edge;
  LineBox? cut;
  for (final line in lines) {
    if (line.bottom <= _epsilon) {
      continue;
    }
    if (line.top < -_epsilon) {
      cut = line;
      continue;
    }
    if (edge == null || line.top < edge) {
      edge = line.top;
    }
  }
  final from = cut?.bottom ?? edge ?? 0;
  double? target;
  double? paragraph;
  var hasAbove = false;
  for (final line in lines) {
    if (line.top >= -_epsilon) {
      continue;
    }
    hasAbove = true;
    if (from - line.top <= viewport + _epsilon &&
        (target == null || line.top < target)) {
      target = line.top;
    }
    if (line.blockTop == line.top &&
        from - line.top <= viewport + _epsilon &&
        (paragraph == null || line.top < paragraph)) {
      paragraph = line.top;
    }
  }
  if (!hasAbove) {
    return null;
  }
  if (target != null) {
    return paragraph != null &&
            paragraph - target <= viewport * (1 - _paragraphRatio)
        ? paragraph
        : target;
  }
  final step = -viewport * _tallStep;
  return cut != null && cut.top > step ? cut.top : step;
}

/// 章节末尾那一屏往上补满需要的位移（负数）；不需要补时返回 `null`。
///
/// 从后一章翻回来、或恢复到末尾附近时用：不然最后一段会顶到屏幕顶端，
/// 下面全是空白。
double? fillLastScreenDelta(List<LineBox> lines, double viewport) {
  if (lines.isEmpty) {
    return null;
  }
  final end = lines.map((line) => line.bottom).reduce(math.max);
  if (end >= viewport - _epsilon) {
    return null;
  }
  double? target;
  for (final line in lines) {
    if (line.top < -_epsilon &&
        end - line.top <= viewport + _epsilon &&
        (target == null || line.top < target)) {
      target = line.top;
    }
  }
  return target;
}

/// 屏幕底部被切到一半的文字行的顶边（按段落断开时是段落顶边）；没有时返回 `null`。
double? cutLineTop(List<LineBox> lines, double viewport) {
  double? top;
  for (final line in lines) {
    if (line.isText &&
        line.top > _epsilon &&
        line.top < viewport &&
        line.bottom > viewport + _epsilon) {
      final breakTop = _breakTop(line, viewport);
      if (top == null || breakTop < top) {
        top = breakTop;
      }
    }
  }
  return top;
}

/// 收集 [viewport] 上下各一屏范围内实际排版出来的文字行与图片。
///
/// 直接读渲染结果而不是用字号估算：标题、注音、图片的高度都不一样。
List<LineBox> collectLineBoxes(RenderBox viewport) {
  final height = viewport.size.height;
  final result = <LineBox>[];
  void visit(RenderObject object) {
    if (object is RenderBox && object.hasSize && object.attached) {
      if (object is RenderParagraph || object is RenderImage) {
        final top = object.localToGlobal(Offset.zero, ancestor: viewport).dy;
        if (top > height * 2 || top + object.size.height < -height * 1.5) {
          return;
        }
        if (object is RenderParagraph) {
          addTextLines(object, top, result);
        } else if (object.size.height > 0) {
          result.add(
            LineBox(top, top + object.size.height, isText: false),
          );
        }
        return;
      }
    }
    object.visitChildren(visit);
  }

  viewport.visitChildren(visit);
  result.sort((a, b) => a.top.compareTo(b.top));
  return result;
}

/// 把 [paragraph] 的每一行加进 [result]；[top] 是它在视口里的顶边。
void addTextLines(
  RenderParagraph paragraph,
  double top,
  List<LineBox> result,
) {
  final length = paragraph.text.toPlainText().length;
  if (length == 0) {
    return;
  }
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: length),
    boxHeightStyle: BoxHeightStyle.max,
  );
  double? firstTop;
  void add(double lineTop, double lineBottom) {
    final blockTop = firstTop ??= top + lineTop;
    result.add(
      LineBox(top + lineTop, top + lineBottom, blockTop: blockTop),
    );
  }

  double? lineTop;
  var lineBottom = 0.0;
  for (final box in boxes) {
    // 同一行里的链接、高亮会拆成多个盒，中线落在行内就并进来。
    if (lineTop != null && (box.top + box.bottom) / 2 < lineBottom) {
      lineTop = box.top < lineTop ? box.top : lineTop;
      lineBottom = box.bottom > lineBottom ? box.bottom : lineBottom;
      continue;
    }
    if (lineTop != null) {
      add(lineTop, lineBottom);
    }
    lineTop = box.top;
    lineBottom = box.bottom;
  }
  if (lineTop != null) {
    add(lineTop, lineBottom);
  }
}

/// 只显示 [bottom] 以上的部分；`null` 表示不裁切。
class BottomLineClipper extends CustomClipper<Rect> {
  const BottomLineClipper(this.bottom);

  final double? bottom;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width, bottom ?? size.height);

  @override
  bool shouldReclip(BottomLineClipper oldClipper) =>
      oldClipper.bottom != bottom;
}
