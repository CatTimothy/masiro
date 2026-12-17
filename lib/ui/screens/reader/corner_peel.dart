import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 从页面一角掀起的仿真翻页。
///
/// 不是把纸角做 2D 镜像：把被掀起的纸角按 64 条铰链卷成一个 3D 纸卷，
/// 再按轻透视投影到屏幕；手指的拖动方向决定折线方向，纸背用纸色明暗
/// 画出卷曲。纸面保持 PageView 的实时内容，只把尚未翻走的部分裁掉。
class CornerPeelOverlay extends StatefulWidget {
  final PageController controller;
  final int pageCount;

  /// 按页号构建整页（必须包含纸张背景和顶/底栏）。
  final Widget Function(int index) pageBuilder;
  final bool rtl;
  final Size size;

  /// 纸张底色：用于绘制卷起的纸张背面。
  final Color paperColor;

  /// 纸张纹理（内置纸/自定义图片）；为空时用 paperColor 纯色。
  final ui.Image? paperTexture;

  /// 把旧页拍成贴图，贴到卷起的纸面上；返回的图由本叠加层释放。
  final ui.Image? Function(int index)? capturePage;

  /// 翻页时固定在底部的旧页页脚（由宿主构建），以及底部安全区。
  final Widget Function(int index)? footerBuilder;
  final double footerBottomInset;

  /// 最近一次手指落点，用来决定从哪一角/哪条边掀起。
  final ValueListenable<Offset?> pointerDown;

  /// 当前手指位置；拖动方向决定折线角度。
  final ValueListenable<Offset?> pointerPosition;

  const CornerPeelOverlay({
    super.key,
    required this.controller,
    required this.pageCount,
    required this.pageBuilder,
    required this.rtl,
    required this.size,
    required this.paperColor,
    required this.pointerDown,
    required this.pointerPosition,
    this.paperTexture,
    this.capturePage,
    this.footerBuilder,
    this.footerBottomInset = 0,
  });

  @override
  State<CornerPeelOverlay> createState() => _CornerPeelOverlayState();
}

class _CornerPeelOverlayState extends State<CornerPeelOverlay> {
  double? _lastPage;
  bool _forward = true;
  bool _turnActive = false;
  bool _lockedAnchorLeft = false;
  double _lockedAnchorY = 0;
  bool _pointerWasDown = false;

  /// 本次翻页锁定的折线方向（由拖动起点指向手指）。锁住后手指抖动也
  /// 不会把翻页方向甩来甩去，松开后整段动画保持同一个角度。
  Offset? _lockedDirection;

  /// 本次翻页捕获到的旧页贴图；卷起的纸面用它显示对应的正文。
  ui.Image? _pageImage;
  int? _pageImageIndex;

  @override
  void didUpdateWidget(covariant CornerPeelOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.pageCount != widget.pageCount) {
      _lastPage = null;
      _forward = true;
      _turnActive = false;
      _lockedAnchorLeft = false;
      _lockedAnchorY = 0;
      _pointerWasDown = false;
      _lockedDirection = null;
      _releasePageImage();
    }
  }

  void _setAnchorFromPointerDown() {
    final down = widget.pointerDown.value;
    final width = widget.size.width;
    final height = widget.size.height;
    // 左右侧优先跟随按下的位置（方便四个角和左右边都能起手）；
    // 按在中间时再按阅读方向和翻页方向决定。上下则分成上角、下角
    // 与中段纸边三种：中段就是「翻右边/左边」的侧边卷起。
    var anchorLeft = widget.rtl ? _forward : !_forward;
    if (down != null) {
      if (down.dx < width * 0.35) {
        anchorLeft = true;
      } else if (down.dx > width * 0.65) {
        anchorLeft = false;
      }
    }
    _lockedAnchorLeft = anchorLeft;
    final cornerZone = height * 0.25;
    var anchorY = down?.dy ?? height;
    if (anchorY <= cornerZone) {
      anchorY = 0;
    } else if (anchorY >= height - cornerZone) {
      anchorY = height;
    } else {
      anchorY = anchorY.clamp(0.0, height).toDouble();
    }
    _lockedAnchorY = anchorY;
  }

  void _releasePageImage() {
    final image = _pageImage;
    _pageImage = null;
    _pageImageIndex = null;
    if (image != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
    }
  }

  @override
  void dispose() {
    _pageImage?.dispose();
    _pageImage = null;
    super.dispose();
  }

  Offset _unit(Offset vector) {
    final length = vector.distance;
    if (length < 1e-6) {
      return Offset.zero;
    }
    return vector / length;
  }

  Offset _rotate(Offset vector, double angle) {
    final c = math.cos(angle);
    final s = math.sin(angle);
    return Offset(
      vector.dx * c - vector.dy * s,
      vector.dx * s + vector.dy * c,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.controller,
        widget.pointerDown,
        widget.pointerPosition,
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
          _pointerWasDown = false;
          _lockedDirection = null;
          _releasePageImage();
          return const SizedBox.shrink();
        }

        // 一次翻页过程中保持同一个目标页；再次按下可以重新抓纸角/纸边，
        // 形成可打断的手势；到达整页位置才结束。
        if (!_turnActive) {
          _turnActive = true;
          _lockedDirection = null;
          final last = _lastPage;
          if (last != null) {
            _forward = page > last;
          }
          _pointerWasDown = widget.pointerPosition.value != null;
          _setAnchorFromPointerDown();
        } else {
          // 已经翻了一段时再次按下：允许重新抓住纸角/纸边，重置方向，
          // 形成可打断的翻页；不改变当前页目标。
          final downNow = widget.pointerPosition.value != null;
          if (downNow && !_pointerWasDown) {
            _lockedDirection = null;
            _setAnchorFromPointerDown();
          }
          _pointerWasDown = downNow;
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

        if (_pageImageIndex != oldIndex) {
          _releasePageImage();
        }
        if (_pageImage == null) {
          final image = widget.capturePage?.call(oldIndex);
          if (image != null) {
            _pageImage = image;
            _pageImageIndex = oldIndex;
          }
        }

        // 按下的侧边和纵向位置在本次翻页开始时锁定，锚点/对点关于页面
        // 中心对称。上角、下角是角；中段是整条侧边的卷起。
        final anchor = Offset(
          _lockedAnchorLeft ? 0 : widget.size.width,
          _lockedAnchorY,
        );
        final opposite = Offset(
          _lockedAnchorLeft ? widget.size.width : 0,
          widget.size.height - _lockedAnchorY,
        );
        final defaultDirection = _unit(opposite - anchor);

        // 折线角度持续跟随手指方向（低通平滑，避免抖动），不再一次锁定。
        // 相对「角点→对角」的偏转夹在 ±0.9 rad 内，既会随手的角度变化，
        // 又仍从当前纸角/侧边掀起。
        final actual = widget.pointerPosition.value;
        if (actual != null) {
          final vector = actual - anchor;
          if (vector.distance > 16) {
            final actualDirection = _unit(vector);
            if (actualDirection != Offset.zero) {
              final baseAngle =
                  math.atan2(defaultDirection.dy, defaultDirection.dx);
              final actualAngle =
                  math.atan2(actualDirection.dy, actualDirection.dx);
              var delta = actualAngle - baseAngle;
              while (delta > math.pi) {
                delta -= 2 * math.pi;
              }
              while (delta < -math.pi) {
                delta += 2 * math.pi;
              }
              delta = delta.clamp(-0.90, 0.90).toDouble();
              final target = _rotate(defaultDirection, delta);
              if (_lockedDirection == null) {
                _lockedDirection = target;
              } else {
                final blended =
                    _lockedDirection! * 0.70 + target * 0.30;
                final normalized = _unit(blended);
                if (normalized != Offset.zero) {
                  _lockedDirection = normalized;
                }
              }
            }
          }
        }
        final direction = _lockedDirection ?? defaultDirection;

        // 先给一个很小的起始角（手指一动就出现），再按 progress 三次方
        // 慢慢长大；到 progress=1 时折线已推过对角。这样既不会“拉很
        // 长才看到动画”，也不会一起手就铺开一大片。
        final p = progress.clamp(0.0, 1.0).toDouble();
        final travel = 0.015 + 0.985 * p * p * p;
        final foldDistance = (opposite - anchor).distance * 2 * travel;
        final pointer = anchor + direction * foldDistance;
        final geometry = CornerCurlGeometry(
          slotSize: widget.size,
          anchor: anchor,
          pointer: pointer,
          curlProgress: progress,
          paperColor: widget.paperColor,
          opacity: progress < 0.8 ? 1 : (1 - progress) / 0.2,
        );
        if (!geometry.hasFold) {
          return const SizedBox.shrink();
        }

        final oldPage = widget.pageBuilder(oldIndex);
        final newPage = widget.pageBuilder(newIndex);
        final pageTexture = _pageImage;
        final fallbackTexture = widget.paperTexture;
        final texture = pageTexture ??
            (fallbackTexture != null &&
                    widget.paperColor.computeLuminance() > 0.35
                ? fallbackTexture
                : null);

        return IgnorePointer(
          child: ExcludeSemantics(
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  newPage,
                  ClipPath(
                    clipper: _PathClipper(geometry.flatRegion),
                    child: oldPage,
                  ),
                  if (!geometry.shadowPath.getBounds().isEmpty)
                    CustomPaint(
                      painter: CornerCurlShadowPainter(
                        path: geometry.shadowPath,
                        color: const Color(0x4D000000)
                            .withValues(alpha: 0.20 * geometry.opacity),
                      ),
                    ),
                  CustomPaint(
                    painter: CornerCurlMeshPainter(
                      positions: geometry.meshPositions,
                      colors: geometry.meshColors,
                      shadeColors: geometry.meshShades,
                      textureCoordinates: geometry.meshUvs,
                      paperTexture: texture,
                      shadowOffset: geometry.normal * 10,
                      shadowOpacity: 0.52 * geometry.opacity,
                    ),
                  ),
                  if (widget.footerBuilder != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: widget.footerBottomInset,
                      child: widget.footerBuilder!(oldIndex),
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

@immutable
class _ProjectedVertex {
  const _ProjectedVertex({
    required this.position,
    required this.color,
    required this.shadeColor,
    required this.uv,
    required this.depth,
  });

  final Offset position;
  final Color color;
  final Color shadeColor;
  final Offset uv;
  final double depth;
}

@immutable
class _CurlMeshData {
  const _CurlMeshData({
    required this.positions,
    required this.colors,
    required this.shades,
    required this.uvs,
  });

  final List<Offset> positions;
  final List<Color> colors;
  final List<Color> shades;
  final List<Offset> uvs;
}

@immutable
class _CurlTriangle {
  const _CurlTriangle({
    required this.positions,
    required this.colors,
    required this.shades,
    required this.uvs,
    required this.depth,
  });

  final List<Offset> positions;
  final List<Color> colors;
  final List<Color> shades;
  final List<Offset> uvs;
  final double depth;
}

/// 3D 纸角几何：折线是 anchor → pointer 的垂直平分线。
///
/// 被掀起一侧按 64 条铰链依次旋转（总角度约 π），得到圆柱形卷曲；
/// 每段再按类似相机聚焦的轻透视投影。另一侧仍平铺，所以旧页不该被
/// 卷走的部分可以继续实时显示。
@immutable
class CornerCurlGeometry {
  factory CornerCurlGeometry({
    required Size slotSize,
    required Offset anchor,
    required Offset pointer,
    required double curlProgress,
    required Color paperColor,
    required double opacity,
  }) {
    final vector = pointer - anchor;
    final length = vector.distance;
    if (length < 1e-6) {
      return CornerCurlGeometry._empty(slotSize);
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
    final flatPolygon = _clipHalfPlane(slotPolygon, mid, normal);
    final flatRegion = _polyPath(flatPolygon);
    final shadowPath = _shadowPath(
      mid,
      normal,
      perpendicular,
      slotSize.longestSide * 1.2,
    );

    var maxS = 0.0;
    for (final corner in slotPolygon) {
      final s = -_signedDistance(corner, mid, normal);
      if (s > maxS) {
        maxS = s;
      }
    }
    final bend = 0.7 * maxS * (1 - curlProgress * curlProgress);
    final mesh = _buildMesh(
      slotSize: slotSize,
      mid: mid,
      normal: normal,
      bend: bend,
      paperColor: paperColor,
      opacity: opacity.clamp(0.0, 1.0).toDouble(),
    );
    return CornerCurlGeometry._folded(
      slotSize: slotSize,
      anchor: anchor,
      pointer: pointer,
      normal: normal,
      mid: mid,
      perpendicular: perpendicular,
      flatRegion: flatRegion,
      shadowPath: shadowPath,
      bend: bend,
      opacity: opacity.clamp(0.0, 1.0).toDouble(),
      meshPositions: mesh.positions,
      meshColors: mesh.colors,
      meshShades: mesh.shades,
      meshUvs: mesh.uvs,
    );
  }

  CornerCurlGeometry._empty(this.slotSize)
      : anchor = Offset.zero,
        pointer = Offset.zero,
        normal = Offset.zero,
        mid = Offset.zero,
        perpendicular = Offset.zero,
        flatRegion = Path(),
        shadowPath = Path(),
        bend = 0,
        opacity = 1,
        meshPositions = const [],
        meshColors = const [],
        meshShades = const [],
        meshUvs = const [],
        hasFold = false;

  const CornerCurlGeometry._folded({
    required this.slotSize,
    required this.anchor,
    required this.pointer,
    required this.normal,
    required this.mid,
    required this.perpendicular,
    required this.flatRegion,
    required this.shadowPath,
    required this.bend,
    required this.opacity,
    required this.meshPositions,
    required this.meshColors,
    required this.meshShades,
    required this.meshUvs,
  }) : hasFold = true;

  final Size slotSize;
  final Offset anchor;
  final Offset pointer;
  final Offset normal;
  final Offset mid;
  final Offset perpendicular;
  final Path flatRegion;
  final Path shadowPath;
  final double bend;
  final double opacity;
  final List<Offset> meshPositions;
  final List<Color> meshColors;
  final List<Color> meshShades;
  final List<Offset> meshUvs;
  final bool hasFold;

  static const double _epsilon = 1e-6;
  static const int _hinges = 64;

  static double _signedDistance(Offset p, Offset origin, Offset normal) {
    return (p.dx - origin.dx) * normal.dx +
        (p.dy - origin.dy) * normal.dy;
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
    Offset mid,
    Offset normal,
    Offset perpendicular,
    double span,
  ) {
    const halfWidth = 5.0;
    final inner = mid - normal * halfWidth;
    final outer = mid + normal * halfWidth;
    return _polyPath(<Offset>[
      inner - perpendicular * span,
      inner + perpendicular * span,
      outer + perpendicular * span,
      outer - perpendicular * span,
    ]);
  }

  static _CurlMeshData _buildMesh({
    required Size slotSize,
    required Offset mid,
    required Offset normal,
    required double bend,
    required Color paperColor,
    required double opacity,
  }) {
    const divisions = 44;
    final width = slotSize.width;
    final height = slotSize.height;
    if (width <= 0 || height <= 0 || opacity <= 0.001) {
      return const _CurlMeshData(
        positions: <Offset>[],
        colors: <Color>[],
        shades: <Color>[],
        uvs: <Offset>[],
      );
    }

    final step = bend / _hinges;
    const angleStep = math.pi / (_hinges + 1);
    double angleFor(int turnIndex) => turnIndex * angleStep;

    _ProjectedVertex project(Offset p) {
      final s = -_signedDistance(p, mid, normal);
      final base = p + normal * s;
      double bentS = s;
      double z = 0;
      double surfaceAngle = 0;
      if (s > 0 && step > _epsilon) {
        final turns = (s / step).floor().clamp(0, _hinges).toInt();
        surfaceAngle = angleFor(turns);
        final sum = turns == 0
            ? 0.0
            : step *
                math.sin(surfaceAngle / 2) /
                math.sin(angleStep / 2);
        final remaining = s - turns * step;
        bentS = sum * math.cos((surfaceAngle - angleStep) / 2) +
            remaining * math.cos(surfaceAngle);
        z = sum * math.sin((surfaceAngle - angleStep) / 2) +
            remaining * math.sin(surfaceAngle);
      } else if (s > 0) {
        // 曲率接近 0 时纸张平折到另一侧。
        bentS = -s;
        surfaceAngle = math.pi;
      }
      final position = base - normal * bentS;
      final depth = 2 * z / (7 * width);
      final q = (1 - depth).clamp(0.15, 1.0).toDouble();
      final ndcY = (-(position.dy / height * 2 - 1) + depth) / q;
      final screenX =
          (((position.dx / width * 2 - 1) / q) + 1) / 2 * width;
      final screenY = (1 - ndcY) / 2 * height;

      final light = 0.84 + 0.16 * math.cos(surfaceAngle - 0.8);
      final darkness = ((1 - light) * 0.55).clamp(0.0, 1.0).toDouble();
      final backBase = paperColor.computeLuminance() > 0.5
          ? Color.lerp(paperColor, Colors.white, 0.18)!
          : paperColor;
      final color = Color.lerp(
        backBase,
        Colors.black,
        darkness,
      )!.withValues(alpha: opacity);
      final shadeColor = Color.lerp(
        Colors.white.withValues(alpha: opacity),
        Colors.black.withValues(alpha: opacity),
        darkness,
      )!;
      return _ProjectedVertex(
        position: Offset(screenX, screenY),
        color: color,
        shadeColor: shadeColor,
        uv: Offset(p.dx / width, p.dy / height),
        depth: z,
      );
    }

    final triangles = <_CurlTriangle>[];
    final grid = List<List<Offset>>.generate(
      divisions + 1,
      (i) => List<Offset>.generate(
        divisions + 1,
        (j) => Offset(
          width * i / divisions,
          height * j / divisions,
        ),
      ),
    );

    List<Offset> clip(Offset a, Offset b, Offset c) {
      final polygon = <Offset>[a, b, c];
      final out = <Offset>[];
      for (var i = 0; i < polygon.length; i++) {
        final current = polygon[i];
        final previous = polygon[(i - 1 + polygon.length) % polygon.length];
        final currentSide = -_signedDistance(current, mid, normal);
        final previousSide = -_signedDistance(previous, mid, normal);
        if (currentSide >= 0) {
          if (previousSide < 0) {
            out.add(
              _intersect(previous, current, mid, Offset(-normal.dx, -normal.dy)),
            );
          }
          out.add(current);
        } else if (previousSide >= 0) {
          out.add(
            _intersect(previous, current, mid, Offset(-normal.dx, -normal.dy)),
          );
        }
      }
      return out;
    }

    void addTriangle(List<Offset> source) {
      if (source.length < 3) {
        return;
      }
      final projected = source.map(project).toList();
      for (var i = 1; i + 1 < projected.length; i++) {
        final a = projected[0];
        final b = projected[i];
        final c = projected[i + 1];
        if ((b.position - a.position).distance < 0.01 &&
            (c.position - a.position).distance < 0.01) {
          continue;
        }
        triangles.add(
          _CurlTriangle(
            positions: [a.position, b.position, c.position],
            colors: [a.color, b.color, c.color],
            shades: [a.shadeColor, b.shadeColor, c.shadeColor],
            uvs: [a.uv, b.uv, c.uv],
            depth: (a.depth + b.depth + c.depth) / 3,
          ),
        );
      }
    }

    for (var i = 0; i < divisions; i++) {
      for (var j = 0; j < divisions; j++) {
        final p00 = grid[i][j];
        final p10 = grid[i + 1][j];
        final p01 = grid[i][j + 1];
        final p11 = grid[i + 1][j + 1];
        final s00 = -_signedDistance(p00, mid, normal);
        final s10 = -_signedDistance(p10, mid, normal);
        final s01 = -_signedDistance(p01, mid, normal);
        final s11 = -_signedDistance(p11, mid, normal);
        if (s00 <= 0 && s10 <= 0 && s01 <= 0 && s11 <= 0) {
          continue;
        }
        addTriangle(clip(p00, p10, p11));
        addTriangle(clip(p00, p11, p01));
      }
    }

    // Flutter 的 Canvas 没有深度缓冲，按 z 从远到近画，卷起来的部分
    // 才能压在平铺页面上。
    triangles.sort((a, b) => a.depth.compareTo(b.depth));
    final positions = <Offset>[];
    final colors = <Color>[];
    final shades = <Color>[];
    final uvs = <Offset>[];
    for (final triangle in triangles) {
      positions.addAll(triangle.positions);
      colors.addAll(triangle.colors);
      shades.addAll(triangle.shades);
      uvs.addAll(triangle.uvs);
    }
    return _CurlMeshData(
      positions: positions,
      colors: colors,
      shades: shades,
      uvs: uvs,
    );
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

/// 把纸张背面的三角形网格画出来：有纸张纹理时用纹理取样，否则用纸色；
/// 网格下方再画一层随纸卷移动的柔和阴影。
class CornerCurlMeshPainter extends CustomPainter {
  final List<Offset> positions;
  final List<Color> colors;
  final List<Color> shadeColors;
  final List<Offset> textureCoordinates;
  final ui.Image? paperTexture;
  final Offset shadowOffset;
  final double shadowOpacity;

  const CornerCurlMeshPainter({
    required this.positions,
    required this.colors,
    required this.shadeColors,
    required this.textureCoordinates,
    required this.paperTexture,
    required this.shadowOffset,
    required this.shadowOpacity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (positions.isEmpty || positions.length % 3 != 0) {
      return;
    }

    final shadowPositions = <Offset>[
      for (final position in positions) position + shadowOffset,
    ];
    final shadowVertices = ui.Vertices(
      ui.VertexMode.triangles,
      shadowPositions,
      colors: List<Color>.filled(
        positions.length,
        Colors.black.withValues(alpha: shadowOpacity),
      ),
    );
    canvas.saveLayer(
      Offset.zero & size,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 16,
          sigmaY: 16,
        ),
    );
    canvas.drawVertices(
      shadowVertices,
      BlendMode.dst,
      Paint(),
    );
    canvas.restore();

    final texture = paperTexture;
    if (texture != null &&
        textureCoordinates.length == positions.length &&
        shadeColors.length == positions.length) {
      final textureCoordinatesInPixels = <Offset>[
        for (final uv in textureCoordinates)
          Offset(uv.dx * texture.width, uv.dy * texture.height),
      ];
      final vertices = ui.Vertices(
        ui.VertexMode.triangles,
        positions,
        textureCoordinates: textureCoordinatesInPixels,
        colors: shadeColors,
      );
      final shader = ui.ImageShader(
        texture,
        ui.TileMode.clamp,
        ui.TileMode.clamp,
        Matrix4.identity().storage,
      );
      canvas.drawVertices(
        vertices,
        BlendMode.modulate,
        Paint()..shader = shader,
      );
    } else {
      final vertices = ui.Vertices(
        ui.VertexMode.triangles,
        positions,
        colors: colors,
      );
      canvas.drawVertices(
        vertices,
        BlendMode.dst,
        Paint(),
      );
    }
  }

  @override
  bool shouldRepaint(CornerCurlMeshPainter oldDelegate) {
    return oldDelegate.positions != positions ||
        oldDelegate.colors != colors ||
        oldDelegate.shadeColors != shadeColors ||
        oldDelegate.textureCoordinates != textureCoordinates ||
        oldDelegate.paperTexture != paperTexture ||
        oldDelegate.shadowOffset != shadowOffset ||
        oldDelegate.shadowOpacity != shadowOpacity;
  }
}

class CornerCurlShadowPainter extends CustomPainter {
  final Path path;
  final Color color;

  const CornerCurlShadowPainter({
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
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
  }

  @override
  bool shouldRepaint(CornerCurlShadowPainter oldDelegate) {
    return oldDelegate.path != path || oldDelegate.color != color;
  }
}
