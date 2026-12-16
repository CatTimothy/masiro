import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 从页面一角掀起的仿真翻页效果。
///
/// 做法参考了 MIT 许可的 flip_page 项目（github.com/frisble/flip_page）里的
/// 折纸几何：以拖拽角点和手指位置确定折线，用半平面裁剪分出未翻折区、
/// 翻折区，再用反射矩阵把翻折区画到手的另一侧。这里没有直接依赖它的 Pager
/// （那会绕开项目现有的 PageView、边界拉章和阅读手势），而是把同一套几何
/// 叠加在现有 PageView 上，用 PageView 的页进度驱动，保持其余交互不变。
class CornerPeelOverlay extends StatefulWidget {
  final PageController controller;
  final int pageCount;

  /// 按页号构建整页（必须包含纸张背景和顶/底栏），用于绘制旧页和新页。
  final Widget Function(int index) pageBuilder;
  final bool rtl;
  final Size size;

  /// 纸张底色：用于绘制掀起的纸张背面。
  final Color paperColor;

  /// 纸张背景：纸张背面也铺同样的纸张纹理；为空则只用 paperColor。
  final Widget? flapBackground;

  /// 最近一次手指落点，用来决定从上方角还是下方角掀起。
  final ValueListenable<Offset?> pointerDown;

  const CornerPeelOverlay({
    super.key,
    required this.controller,
    required this.pageCount,
    required this.pageBuilder,
    required this.rtl,
    required this.size,
    required this.paperColor,
    required this.pointerDown,
    this.flapBackground,
  });

  @override
  State<CornerPeelOverlay> createState() => _CornerPeelOverlayState();
}

class _CornerPeelOverlayState extends State<CornerPeelOverlay> {
  double? _lastPage;
  bool _forward = true;
  bool _turnActive = false;
  bool _lockedFromTop = false;

  @override
  void didUpdateWidget(covariant CornerPeelOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.pageCount != widget.pageCount) {
      _lastPage = null;
      _forward = true;
      _turnActive = false;
      _lockedFromTop = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.controller,
        widget.pointerDown,
      ]),
      builder: (context, _) {
        final controller = widget.controller;
        if (!controller.hasClients) {
          return const SizedBox.shrink();
        }
        final page = controller.page;
        if (page == null) {
          return const SizedBox.shrink();
        }

        final atRest = page == page.roundToDouble();
        if (atRest) {
          _turnActive = false;
          _lastPage = page;
          return const SizedBox.shrink();
        }

        // 一次翻页过程中锁定方向：手指往回拉也只在原方向上收回，不把
        // 翻页的角从一侧甩到另一侧。到达整页位置才解除锁定。
        if (!_turnActive) {
          _turnActive = true;
          final last = _lastPage;
          if (last != null) {
            _forward = page > last;
          }
          final down = widget.pointerDown.value;
          _lockedFromTop =
              down != null && down.dy < widget.size.height / 2;
        }
        _lastPage = page;
        final lower = page.floor();
        final fraction = page - lower;
        if (fraction <= 0.002 || fraction >= 0.998) {
          return const SizedBox.shrink();
        }

        final oldIndex = _forward ? lower : lower + 1;
        final newIndex = _forward ? lower + 1 : lower;
        if (oldIndex < 0 ||
            newIndex < 0 ||
            oldIndex >= widget.pageCount ||
            newIndex >= widget.pageCount) {
          return const SizedBox.shrink();
        }
        final progress = _forward ? fraction : 1 - fraction;

        // 左/右角由阅读方向和翻页方向决定；上/下角在本次翻页开始时锁定。
        final anchorLeft = widget.rtl ? _forward : !_forward;
        final anchor = Offset(
          anchorLeft ? 0 : widget.size.width,
          _lockedFromTop ? 0 : widget.size.height,
        );
        final opposite = Offset(
          anchor.dx == 0 ? widget.size.width : 0,
          anchor.dy == 0 ? widget.size.height : 0,
        );
        // 翻完整页时把折线推过对角角点，否则旧页会剩下一半留在画面上。
        final travel = (progress * 2).clamp(0.0, 2.0).toDouble();
        final pointer = Offset(
          anchor.dx + (opposite.dx - anchor.dx) * travel,
          anchor.dy + (opposite.dy - anchor.dy) * travel,
        );
        final geometry = CornerFoldGeometry(
          slotSize: widget.size,
          anchor: anchor,
          pointer: pointer,
        );
        if (!geometry.hasFold) {
          return const SizedBox.shrink();
        }

        final newPage = widget.pageBuilder(newIndex);
        final flatOldPage = widget.pageBuilder(oldIndex);
        final begin = Alignment(
          anchor.dx == 0 ? 1 : -1,
          anchor.dy == 0 ? 1 : -1,
        );
        final end = Alignment(-begin.x, -begin.y);

        return IgnorePointer(
          child: ExcludeSemantics(
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  newPage,
                  ClipPath(
                    clipper: _PathClipper(geometry.unfoldedRegion),
                    child: flatOldPage,
                  ),
                  ClipPath(
                    clipper: _PathClipper(geometry.unfoldedRegion),
                    child: CustomPaint(
                      painter: CornerFoldShadowPainter(
                        path: geometry.shadowPath,
                        color: const Color(0x55000000),
                      ),
                    ),
                  ),
                  Transform(
                    transform: geometry.reflectionMatrix,
                    child: ClipPath(
                      clipper: _PathClipper(geometry.foldedPolygon),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(color: widget.paperColor),
                          if (widget.flapBackground != null)
                            widget.flapBackground!,
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: begin,
                                end: end,
                                colors: [
                                  Color.lerp(
                                    widget.paperColor,
                                    Colors.white,
                                    0.30,
                                  )!.withValues(alpha: 0.35),
                                  Color.lerp(
                                    widget.paperColor,
                                    Colors.black,
                                    0.32,
                                  )!.withValues(alpha: 0.38),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 折纸几何：折线是 anchor → pointer 的垂直平分线。
///
/// 只依赖 2D 反射和半平面裁剪，不涉及相机或透视；对文字/图片页面都适用。
/// 结构与数学直接参考 flip_page 的 FoldGeometry（MIT，Copyright (c) 2026
/// Nicola Mazzocato），许可证全文见 third_party/flip_page/LICENSE。
@immutable
class CornerFoldGeometry {
  factory CornerFoldGeometry({
    required Size slotSize,
    required Offset anchor,
    required Offset pointer,
  }) {
    final vector = pointer - anchor;
    final length = vector.distance;
    if (length < _epsilon) {
      return CornerFoldGeometry._unfolded(
        slotSize: slotSize,
        anchor: anchor,
        pointer: pointer,
      );
    }

    final normal = Offset(vector.dx / length, vector.dy / length);
    final mid = Offset(
      (anchor.dx + pointer.dx) / 2,
      (anchor.dy + pointer.dy) / 2,
    );
    final perpendicular = Offset(-normal.dy, normal.dx);
    final slotPolygon = <Offset>[
      Offset.zero,
      Offset(slotSize.width, 0),
      Offset(slotSize.width, slotSize.height),
      Offset(0, slotSize.height),
    ];
    final unfolded = _clipHalfPlane(slotPolygon, mid, normal);
    final folded = _clipHalfPlane(
      slotPolygon,
      mid,
      Offset(-normal.dx, -normal.dy),
    );
    final foldPoints = _foldEdgePoints(slotSize, mid, perpendicular);
    final chord = foldPoints.length == 2
        ? (foldPoints[0] - foldPoints[1]).distance
        : 0.0;
    // 把折线向纸张被掀起的角一侧鼓一点，看起来是卷曲的纸边而不是
    // 一条完全笔直的折痕。起始时折线很短，鼓量也跟着收敛。
    final curlControl = mid - normal * (chord * 0.20);
    final shortest = slotSize.width < slotSize.height
        ? slotSize.width
        : slotSize.height;
    final roundedFolded = _roundCornerVertices(
      folded,
      anchor,
      shortest * 0.06,
    );
    return CornerFoldGeometry._folded(
      slotSize: slotSize,
      anchor: anchor,
      pointer: pointer,
      normal: normal,
      mid: mid,
      perpendicular: perpendicular,
      unfolded: unfolded,
      folded: roundedFolded,
      foldPoints: foldPoints,
      curlControl: curlControl,
    );
  }

  CornerFoldGeometry._unfolded({
    required this.slotSize,
    required this.anchor,
    required this.pointer,
  })  : hasFold = false,
        reflectionMatrix = Matrix4.identity(),
        unfoldedRegion = Path()
          ..addRect(Rect.fromLTWH(0, 0, slotSize.width, slotSize.height)),
        foldedPolygon = Path(),
        shadowPath = Path();

  CornerFoldGeometry._folded({
    required this.slotSize,
    required this.anchor,
    required this.pointer,
    required Offset normal,
    required Offset mid,
    required Offset perpendicular,
    required List<Offset> unfolded,
    required List<Offset> folded,
    required List<Offset> foldPoints,
    required Offset curlControl,
  })  : hasFold = true,
        reflectionMatrix = _reflectionMatrix(normal, mid),
        unfoldedRegion = _curvedFoldPath(
          unfolded,
          foldPoints,
          curlControl,
        ) ?? _polyPath(unfolded),
        foldedPolygon = _curvedFoldPath(
          folded,
          foldPoints,
          curlControl,
        ) ?? _polyPath(folded),
        shadowPath = _shadowPath(unfolded, mid, perpendicular, normal);

  final Size slotSize;
  final Offset anchor;
  final Offset pointer;

  final bool hasFold;
  final Matrix4 reflectionMatrix;
  final Path unfoldedRegion;
  final Path foldedPolygon;
  final Path shadowPath;

  static const double _epsilon = 1e-6;

  static List<Offset> _foldEdgePoints(
    Size size,
    Offset mid,
    Offset perpendicular,
  ) {
    final points = <Offset>[];
    void add(Offset point) {
      if (point.dx < -1e-3 ||
          point.dx > size.width + 1e-3 ||
          point.dy < -1e-3 ||
          point.dy > size.height + 1e-3) {
        return;
      }
      if (points.any((p) => (p - point).distance < 1e-3)) {
        return;
      }
      points.add(
        Offset(
          point.dx.clamp(0.0, size.width).toDouble(),
          point.dy.clamp(0.0, size.height).toDouble(),
        ),
      );
    }

    if (perpendicular.dx.abs() > _epsilon) {
      for (final x in <double>[0, size.width]) {
        final t = (x - mid.dx) / perpendicular.dx;
        add(Offset(x, mid.dy + t * perpendicular.dy));
      }
    }
    if (perpendicular.dy.abs() > _epsilon) {
      for (final y in <double>[0, size.height]) {
        final t = (y - mid.dy) / perpendicular.dy;
        add(Offset(mid.dx + t * perpendicular.dx, y));
      }
    }
    return points;
  }

  static Offset _toward(Offset from, Offset to, double distance) {
    final delta = to - from;
    final length = delta.distance;
    if (length < _epsilon) {
      return from;
    }
    final t = (distance / length).clamp(0.0, 0.45).toDouble();
    return from + delta * t;
  }

  /// 把被掀起那一角的尖角圆掉：真实纸角卷起来时不会是一个尖三角。
  static List<Offset> _roundCornerVertices(
    List<Offset> vertices,
    Offset corner,
    double radius,
  ) {
    final index = _vertexIndex(vertices, corner);
    if (index < 0 || vertices.length < 3) {
      return vertices;
    }
    final count = vertices.length;
    final previous = vertices[(index - 1 + count) % count];
    final next = vertices[(index + 1) % count];
    final start = _toward(corner, previous, radius);
    final end = _toward(corner, next, radius);
    final rounded = <Offset>[];
    for (var i = 0; i < count; i++) {
      if (i != index) {
        rounded.add(vertices[i]);
        continue;
      }
      const steps = 6;
      for (var step = 0; step <= steps; step++) {
        final t = step / steps;
        final mt = 1 - t;
        rounded.add(
          start * (mt * mt) + corner * (2 * mt * t) + end * (t * t),
        );
      }
    }
    return rounded;
  }

  static int _vertexIndex(List<Offset> vertices, Offset point) {
    for (var i = 0; i < vertices.length; i++) {
      if ((vertices[i] - point).distance < 1e-3) {
        return i;
      }
    }
    return -1;
  }

  /// 把多边形与折线相交的那条边换成一条二次曲线。
  static Path? _curvedFoldPath(
    List<Offset> vertices,
    List<Offset> foldPoints,
    Offset control,
  ) {
    if (foldPoints.length != 2 || vertices.length < 3) {
      return null;
    }
    var start = _vertexIndex(vertices, foldPoints[0]);
    var end = _vertexIndex(vertices, foldPoints[1]);
    if (start < 0 || end < 0) {
      return null;
    }
    final count = vertices.length;
    if ((start + 1) % count != end) {
      if ((end + 1) % count != start) {
        return null;
      }
      final swap = start;
      start = end;
      end = swap;
    }
    final path = Path()
      ..moveTo(vertices[start].dx, vertices[start].dy)
      ..quadraticBezierTo(
        control.dx,
        control.dy,
        vertices[end].dx,
        vertices[end].dy,
      );
    var index = (end + 1) % count;
    while (index != start) {
      path.lineTo(vertices[index].dx, vertices[index].dy);
      index = (index + 1) % count;
    }
    path.close();
    return path;
  }

  static Matrix4 _reflectionMatrix(Offset normal, Offset mid) {
    final nx = normal.dx;
    final ny = normal.dy;
    final k = 2 * (nx * mid.dx + ny * mid.dy);
    return Matrix4.identity()
      ..setEntry(0, 0, 1 - 2 * nx * nx)
      ..setEntry(0, 1, -2 * nx * ny)
      ..setEntry(0, 3, k * nx)
      ..setEntry(1, 0, -2 * nx * ny)
      ..setEntry(1, 1, 1 - 2 * ny * ny)
      ..setEntry(1, 3, k * ny);
  }

  static List<Offset> _clipHalfPlane(
    List<Offset> polygon,
    Offset origin,
    Offset normal,
  ) {
    if (polygon.isEmpty) {
      return const [];
    }
    final out = <Offset>[];
    for (var i = 0; i < polygon.length; i++) {
      final current = polygon[i];
      final previous = polygon[(i - 1 + polygon.length) % polygon.length];
      final currentSide = _signedDistance(current, origin, normal);
      final previousSide = _signedDistance(previous, origin, normal);
      if (currentSide >= 0) {
        if (previousSide < 0) {
          out.add(_intersect(previous, current, origin, normal));
        }
        out.add(current);
      } else if (previousSide >= 0) {
        out.add(_intersect(previous, current, origin, normal));
      }
    }
    return out;
  }

  static double _signedDistance(Offset p, Offset origin, Offset normal) {
    return (p.dx - origin.dx) * normal.dx + (p.dy - origin.dy) * normal.dy;
  }

  static Offset _intersect(
    Offset a,
    Offset b,
    Offset origin,
    Offset normal,
  ) {
    final da = _signedDistance(a, origin, normal);
    final db = _signedDistance(b, origin, normal);
    final denominator = da - db;
    if (denominator.abs() < _epsilon) {
      return a;
    }
    final t = da / denominator;
    return Offset(a.dx + t * (b.dx - a.dx), a.dy + t * (b.dy - a.dy));
  }

  static Path _polyPath(List<Offset> vertices) {
    final path = Path();
    if (vertices.isEmpty) {
      return path;
    }
    path.moveTo(vertices.first.dx, vertices.first.dy);
    for (var i = 1; i < vertices.length; i++) {
      path.lineTo(vertices[i].dx, vertices[i].dy);
    }
    path.close();
    return path;
  }

  static Path _shadowPath(
    List<Offset> unfolded,
    Offset mid,
    Offset perpendicular,
    Offset normal,
  ) {
    if (unfolded.isEmpty) {
      return Path();
    }
    const stripOffset = 0.5;
    const span = 10000.0;
    final inner = Offset(
      mid.dx + stripOffset * normal.dx,
      mid.dy + stripOffset * normal.dy,
    );
    var result = <Offset>[
      mid - perpendicular * span,
      mid + perpendicular * span,
      inner + perpendicular * span,
      inner - perpendicular * span,
    ];
    for (var i = 0; i < unfolded.length; i++) {
      final a = unfolded[i];
      final b = unfolded[(i + 1) % unfolded.length];
      final edge = b - a;
      final edgeNormal = Offset(-edge.dy, edge.dx);
      final length = edgeNormal.distance;
      if (length < _epsilon) {
        continue;
      }
      result = _clipHalfPlane(
        result,
        a,
        Offset(edgeNormal.dx / length, edgeNormal.dy / length),
      );
      if (result.isEmpty) {
        return Path();
      }
    }
    return _polyPath(result);
  }
}

class _PathClipper extends CustomClipper<Path> {
  final Path path;

  const _PathClipper(this.path);

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(_PathClipper oldClipper) => oldClipper.path != path;
}

class CornerFoldShadowPainter extends CustomPainter {
  final Path path;
  final Color color;

  const CornerFoldShadowPainter({
    required this.path,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (path.getBounds().isEmpty) {
      return;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
  }

  @override
  bool shouldRepaint(CornerFoldShadowPainter oldDelegate) {
    return oldDelegate.path != path || oldDelegate.color != color;
  }
}
