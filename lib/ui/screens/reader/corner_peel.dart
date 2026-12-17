import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 从页面一角掀起的仿真翻页。
///
/// 不是把纸角做 2D 镜像：把被掀起的纸角按 64 条铰链卷成一个 3D 纸卷，
/// 再按轻透视投影到屏幕；折线直接跟当前手指位置走。正面的旧页贴图显示
/// 正文，背面是纸张纹理 + 阴影，不把正文透到纸背；还有折线处和纸卷的
/// 投影阴影。尚未翻走的部分裁出来继续显示 PageView 的实时内容。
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

  /// 最近一次手指落点，用来决定从哪一角/哪条边掀起。
  final ValueListenable<Offset?> pointerDown;

  /// 当前手指位置；拖动方向决定折线角度。
  final ValueListenable<Offset?> pointerPosition;

  /// 音量键/方向键翻页：整条侧边卷起，而不是从一个纸角掀起。
  final ValueListenable<bool>? edgeTurn;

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
    this.edgeTurn,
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

  /// 当前手指位置和松手后的过渡状态：拖动时折线直接跟手指走，
  /// 松手后从最后手指位置平滑过渡到 PageView 的收页进度。
  Offset? _lastActualPointer;
  Offset? _anchorPointerDown;
  Offset? _lockedDirection;
  bool _releaseActive = false;
  Offset? _releasePointer;
  double _releaseProgress = 0;

  /// 本次翻页捕获到的旧页贴图；只贴在纸卷的正面，背面保持空白纸。
  ui.Image? _pageImage;
  int? _pageImageIndex;

  /// 正反面合成到一张图集里，整张网格只画一次；避免正反面分两次
  /// drawVertices 在交界处留下半透明缝，也减少一次 draw。
  ui.Image? _meshAtlas;
  ui.Image? _atlasFrontSource;
  ui.Image? _atlasBackSource;
  Color? _atlasPaperColor;

  /// 翻页过程中缓存当前旧页/新页的 widget，避免每一帧都重建整页文字。
  int? _cacheOldIndex;
  int? _cacheNewIndex;
  Widget? _cacheOldPage;
  Widget? _cacheNewPage;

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
      _lastActualPointer = null;
      _lockedDirection = null;
      _releaseActive = false;
      _releasePointer = null;
      _releaseProgress = 0;
      _releasePageImage();
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.pageCount != widget.pageCount) {
      _cacheOldIndex = null;
      _cacheNewIndex = null;
      _cacheOldPage = null;
      _cacheNewPage = null;
    }
  }

  void _setAnchorFromPointerDown() {
    final down = widget.pointerDown.value;
    if (widget.edgeTurn?.value ?? false) {
      _lockedAnchorLeft = widget.rtl ? _forward : !_forward;
      _lockedAnchorY = widget.size.height / 2;
      _anchorPointerDown = null;
      return;
    }
    // 同一个按下点（同一根手指）在整个手势里锁死纸角侧边；反向拖回时
    // PageView 的 _forward 会翻转，但纸角不能跟着跳到另一边。
    if (down != null && down == _anchorPointerDown) {
      return;
    }
    _anchorPointerDown = down;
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

  void _releaseMeshAtlas() {
    final atlas = _meshAtlas;
    _meshAtlas = null;
    _atlasFrontSource = null;
    _atlasBackSource = null;
    _atlasPaperColor = null;
    if (atlas != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => atlas.dispose());
    }
  }

  void _ensureMeshAtlas() {
    final frontSource = _pageImage ?? widget.paperTexture;
    final backSource = widget.paperTexture;
    if (frontSource == null && backSource == null) {
      if (_meshAtlas != null) {
        _releaseMeshAtlas();
      }
      return;
    }
    if (_meshAtlas != null &&
        identical(_atlasFrontSource, frontSource) &&
        identical(_atlasBackSource, backSource) &&
        _atlasPaperColor == widget.paperColor) {
      return;
    }
    final old = _meshAtlas;
    _meshAtlas = null;
    final width = (frontSource?.width ?? backSource?.width ?? 64).toDouble();
    final height =
        (frontSource?.height ?? backSource?.height ?? 64).toDouble();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint();
    // 先给两半铺不透明纸底：页面抓图或纸背贴图带 alpha 时，也不会透出
    // 下面正在翻的页（之前高亮空白区透明灰层的来源）。
    final opaquePaper = widget.paperColor.a < 0.999
        ? const Color(0xFFE8D8B8)
        : widget.paperColor.withValues(alpha: 1);
    final basePaint = Paint()..color = opaquePaper;
    canvas.drawRect(Rect.fromLTWH(0, 0, width, height), basePaint);
    canvas.drawRect(Rect.fromLTWH(0, height, width, height), basePaint);
    if (frontSource != null) {
      canvas.drawImageRect(
        frontSource,
        Rect.fromLTWH(
          0,
          0,
          frontSource.width.toDouble(),
          frontSource.height.toDouble(),
        ),
        Rect.fromLTWH(0, 0, width, height),
        paint,
      );
    } else {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width, height),
        Paint()..color = opaquePaper,
      );
    }
    if (backSource != null) {
      canvas.drawImageRect(
        backSource,
        Rect.fromLTWH(
          0,
          0,
          backSource.width.toDouble(),
          backSource.height.toDouble(),
        ),
        Rect.fromLTWH(0, height, width, height),
        paint,
      );
    } else {
      canvas.drawRect(
        Rect.fromLTWH(0, height, width, height),
        Paint()..color = opaquePaper,
      );
    }
    _meshAtlas = recorder
        .endRecording()
        .toImageSync(width.round(), (height * 2).round());
    _atlasFrontSource = frontSource;
    _atlasBackSource = backSource;
    _atlasPaperColor = widget.paperColor;
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  void _releasePageImage() {
    _releaseMeshAtlas();
    final image = _pageImage;
    _pageImage = null;
    _pageImageIndex = null;
    if (image != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
    }
  }

  @override
  void dispose() {
    _meshAtlas?.dispose();
    _meshAtlas = null;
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
        if (widget.edgeTurn != null) widget.edgeTurn!,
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
          final pointerUp = widget.pointerPosition.value == null;
          _pointerWasDown = false;
          // 手指还按着但从整数页继续拖时保留方向，避免跨页时突然回到默认角。
          if (pointerUp) {
            _lockedDirection = null;
          }
          _lastActualPointer = null;
          _releaseActive = false;
          _releasePointer = null;
          _releaseProgress = 0;
          _releasePageImage();
          _cacheOldIndex = null;
          _cacheNewIndex = null;
          _cacheOldPage = null;
          _cacheNewPage = null;
          return const SizedBox.shrink();
        }

        final pointerNow = widget.pointerPosition.value;
        final downNow = pointerNow != null;
        final justReleased = _turnActive && !downNow && _pointerWasDown;

        // 一次翻页过程中保持同一个目标页；再次按下可以重新抓纸角/纸边，
        // 形成可打断的手势；到达整页位置才结束。
        if (!_turnActive) {
          _turnActive = true;
          _releaseActive = false;
          _releasePointer = null;
          _releaseProgress = 0;
          final last = _lastPage;
          if (last != null) {
            _forward = page > last;
          }
          _pointerWasDown = downNow;
          _lastActualPointer = pointerNow;
          _setAnchorFromPointerDown();
        } else {
          // 已经翻了一段时再次按下：恢复为跟手，但保持原来的纸角/方向，
          // 避免中途重新选角导致翻角方向突然抽风；拖动仍可反向打断。
          if (downNow && !_pointerWasDown) {
            _releaseActive = false;
            _releasePointer = null;
          }
          _pointerWasDown = downNow;
        }
        if (pointerNow != null) {
          _lastActualPointer = pointerNow;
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
        if (justReleased) {
          final releasedAt = _lastActualPointer;
          if (releasedAt != null) {
            _releaseActive = true;
            _releasePointer = releasedAt;
            _releaseProgress = progress;
          }
        }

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
        _ensureMeshAtlas();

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

        // 折线角度持续跟随手指方向（低通 + 每帧限速），角能自由转，
        // 但手指快速绕动时不会被甩到另一侧。
        if (pointerNow != null) {
          final vector = pointerNow - anchor;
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
              final current = _lockedDirection ?? defaultDirection;
              final proposed = _unit(current * 0.82 + target * 0.18);
              var step = math.atan2(proposed.dy, proposed.dx) -
                  math.atan2(current.dy, current.dx);
              while (step > math.pi) {
                step -= 2 * math.pi;
              }
              while (step < -math.pi) {
                step += 2 * math.pi;
              }
              step = step.clamp(-0.06, 0.06).toDouble();
              _lockedDirection = _rotate(current, step);
            }
          }
        }
        final direction = _lockedDirection ?? defaultDirection;

        // 拖动时角的大小跟手指离锚点的距离，折线方向固定为角点→对角；
        // 轻点/松手后用 progress³ 推到对角。
        final p = progress.clamp(0.0, 1.0).toDouble();
        double travelFor(double value) =>
            0.015 + 0.985 * value * value * value;
        final foldDistance =
            (opposite - anchor).distance * 2 * travelFor(p);
        final synthetic = anchor + direction * foldDistance;
        Offset pointer;
        if (pointerNow != null) {
          // 拖动中：手指离锚点的距离实时决定角的大小，折线方向固定，
          // 手指绕到锚点另一侧或抖动时不会突然翻向。
          pointer = anchor + direction * (pointerNow - anchor).distance;
        } else if (_releaseActive && _releasePointer != null) {
          // 松手后：从最后手指位置平滑过渡到 PageView 的收页位置。
          final releaseBase =
              anchor + direction * ((opposite - anchor).distance *
                  2 *
                  travelFor(_releaseProgress));
          final correction = _releasePointer! - releaseBase;
          final denominator =
              p >= _releaseProgress ? 1 - _releaseProgress : _releaseProgress;
          final blend = denominator > 1e-6
              ? (1 - (p - _releaseProgress).abs() / denominator)
                  .clamp(0.0, 1.0)
                  .toDouble()
              : 0.0;
          pointer = synthetic + correction * blend;
        } else {
          pointer = synthetic;
        }
        final geometry = CornerCurlGeometry(
          slotSize: widget.size,
          anchor: anchor,
          pointer: pointer,
          curlProgress: progress,
          paperColor: widget.paperColor,
          opacity: 1,
          meshDivisions: (widget.edgeTurn?.value ?? false) ? 32 : 44,
        );
        if (!geometry.hasFold) {
          return const SizedBox.shrink();
        }

        final Widget oldPage;
        if (_cacheOldIndex == oldIndex && _cacheOldPage != null) {
          oldPage = _cacheOldPage!;
        } else {
          oldPage = RepaintBoundary(child: widget.pageBuilder(oldIndex));
          _cacheOldIndex = oldIndex;
          _cacheOldPage = oldPage;
        }
        final Widget newPage;
        if (_cacheNewIndex == newIndex && _cacheNewPage != null) {
          newPage = _cacheNewPage!;
        } else {
          newPage = RepaintBoundary(child: widget.pageBuilder(newIndex));
          _cacheNewIndex = newIndex;
          _cacheNewPage = newPage;
        }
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
                  CustomPaint(
                    painter: CornerCurlMeshPainter(
                      positions: geometry.meshPositions,
                      colors: geometry.meshColors,
                      shadeColors: geometry.meshShades,
                      backColors: geometry.meshBackColors,
                      backShadeColors: geometry.meshBackShades,
                      textureCoordinates: geometry.meshUvs,
                      faces: geometry.meshFaces,
                      texture: _meshAtlas,
                      shadowOffset: -geometry.normal * 18,
                      shadowOpacity: 0.42 * geometry.opacity,
                      normal: geometry.normal,
                      mid: geometry.mid,
                      flatRegion: geometry.flatRegion,
                      shadowOutline: geometry.meshShadowOutline,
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

@immutable
class _ProjectedVertex {
  const _ProjectedVertex({
    required this.position,
    required this.color,
    required this.shadeColor,
    required this.backColor,
    required this.backShadeColor,
    required this.uv,
    required this.depth,
  });

  final Offset position;
  final Color color;
  final Color shadeColor;
  final Color backColor;
  final Color backShadeColor;
  final Offset uv;
  final double depth;
}

@immutable
class _CurlMeshData {
  const _CurlMeshData({
    required this.positions,
    required this.colors,
    required this.shades,
    required this.backColors,
    required this.backShades,
    required this.faces,
    required this.uvs,
    required this.shadowOutline,
  });

  final List<Offset> positions;
  final List<Color> colors;
  final List<Color> shades;
  final List<Color> backColors;
  final List<Color> backShades;
  final List<bool> faces;
  final List<Offset> uvs;
  final List<Offset> shadowOutline;
}

@immutable
class _CurlTriangle {
  const _CurlTriangle({
    required this.positions,
    required this.colors,
    required this.shades,
    required this.backColors,
    required this.backShades,
    required this.front,
    required this.uvs,
    required this.depth,
  });

  final List<Offset> positions;
  final List<Color> colors;
  final List<Color> shades;
  final List<Color> backColors;
  final List<Color> backShades;
  final bool front;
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
    int meshDivisions = 44,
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
    final slotPolygon = <Offset>[
      Offset.zero,
      Offset(slotSize.width, 0),
      Offset(slotSize.width, slotSize.height),
      Offset(0, slotSize.height),
    ];
    final flatPolygon = _clipHalfPlane(slotPolygon, mid, normal);
    final flatRegion = _polyPath(flatPolygon);

    var maxS = 0.0;
    for (final corner in slotPolygon) {
      final s = -_signedDistance(corner, mid, normal);
      if (s > maxS) {
        maxS = s;
      }
    }
    final bend = maxS * (1 - curlProgress * curlProgress);
    final mesh = _buildMesh(
      slotSize: slotSize,
      mid: mid,
      normal: normal,
      bend: bend,
      paperColor: paperColor,
      opacity: opacity.clamp(0.0, 1.0).toDouble(),
      divisions: meshDivisions,
    );
    return CornerCurlGeometry._folded(
      slotSize: slotSize,
      anchor: anchor,
      pointer: pointer,
      normal: normal,
      mid: mid,
      flatRegion: flatRegion,
      bend: bend,
      opacity: opacity.clamp(0.0, 1.0).toDouble(),
      meshPositions: mesh.positions,
      meshColors: mesh.colors,
      meshShades: mesh.shades,
      meshBackColors: mesh.backColors,
      meshBackShades: mesh.backShades,
      meshFaces: mesh.faces,
      meshUvs: mesh.uvs,
      meshShadowOutline: mesh.shadowOutline,
    );
  }

  CornerCurlGeometry._empty(this.slotSize)
      : anchor = Offset.zero,
        pointer = Offset.zero,
        normal = Offset.zero,
        mid = Offset.zero,
        flatRegion = Path(),
        bend = 0,
        opacity = 1,
        meshPositions = const [],
        meshColors = const [],
        meshShades = const [],
        meshBackColors = const [],
        meshBackShades = const [],
        meshFaces = const [],
        meshUvs = const [],
        meshShadowOutline = const [],
        hasFold = false;

  const CornerCurlGeometry._folded({
    required this.slotSize,
    required this.anchor,
    required this.pointer,
    required this.normal,
    required this.mid,
    required this.flatRegion,
    required this.bend,
    required this.opacity,
    required this.meshPositions,
    required this.meshColors,
    required this.meshShades,
    required this.meshBackColors,
    required this.meshBackShades,
    required this.meshFaces,
    required this.meshUvs,
    required this.meshShadowOutline,
  }) : hasFold = true;

  final Size slotSize;
  final Offset anchor;
  final Offset pointer;
  final Offset normal;
  final Offset mid;
  final Path flatRegion;
  final double bend;
  final double opacity;
  final List<Offset> meshPositions;
  final List<Color> meshColors;
  final List<Color> meshShades;
  final List<Color> meshBackColors;
  final List<Color> meshBackShades;
  final List<bool> meshFaces;
  final List<Offset> meshUvs;
  final List<Offset> meshShadowOutline;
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

  static _CurlMeshData _buildMesh({
    required Size slotSize,
    required Offset mid,
    required Offset normal,
    required double bend,
    required Color paperColor,
    required double opacity,
    required int divisions,
  }) {
    final width = slotSize.width;
    final height = slotSize.height;
    if (width <= 0 || height <= 0 || opacity <= 0.001) {
      return const _CurlMeshData(
        positions: <Offset>[],
        colors: <Color>[],
        shades: <Color>[],
        backColors: <Color>[],
        backShades: <Color>[],
        faces: <bool>[],
        uvs: <Offset>[],
        shadowOutline: <Offset>[],
      );
    }

    final step = bend / _hinges;
    const angleStep = math.pi / (_hinges + 1);
    // 网格往手指侧多铺 3px，盖住旧页裁切和网格之间的抗锯齿缝。
    const overlap = 6.0;
    final clipOrigin = mid + normal * overlap;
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

      // 内侧朝外缘（接近折线/轮廓一侧）压暗，和背面在交界处接近，
      // 避免一条高亮边以及正反面交界的锯齿配色。
      final frontLight =
          s < 0 ? 0.95 : 0.68 + 0.15 * math.cos(surfaceAngle);
      final frontDarkness =
          ((1 - frontLight) * 0.55).clamp(0.0, 1.0).toDouble();
      // 纸背是一条连续的卷面：沿纸张离折线的距离做明暗渐变，避免大块
      // 卷面落在同一铰链角度时变成一块纯色。越靠折线越暗，外侧较亮。
      final angleT = ((surfaceAngle - math.pi / 2) / (math.pi / 2))
          .clamp(0.0, 1.0)
          .toDouble();
      final backLight = 0.84 + 0.14 * angleT;
      final backDarkness =
          ((1 - backLight) * 0.90).clamp(0.0, 1.0).toDouble();
      final backBase = paperColor.computeLuminance() > 0.5
          ? Color.lerp(paperColor, Colors.white, 0.18)!
          : paperColor;
      final color = Color.lerp(
        paperColor,
        Colors.black,
        frontDarkness,
      )!.withValues(alpha: opacity);
      final shadeColor = Color.lerp(
        Colors.white.withValues(alpha: opacity),
        Colors.black.withValues(alpha: opacity),
        frontDarkness,
      )!;
      final backColor = Color.lerp(
        backBase,
        Colors.black,
        backDarkness,
      )!.withValues(alpha: opacity);
      final backShadeColor = Color.lerp(
        Colors.white.withValues(alpha: opacity),
        Colors.black.withValues(alpha: opacity),
        backDarkness,
      )!;
      return _ProjectedVertex(
        position: Offset(screenX, screenY),
        color: color,
        shadeColor: shadeColor,
        backColor: backColor,
        backShadeColor: backShadeColor,
        uv: Offset(p.dx / width, p.dy / height),
        depth: z,
      );
    }

    final triangles = <_CurlTriangle>[];
    // 网格在整页四周多铺 8px 纸边，遮住自由边的锯齿与露出的目标页文字。
    const pageOverlap = 16.0;
    final grid = List<List<Offset>>.generate(
      divisions + 1,
      (i) => List<Offset>.generate(
        divisions + 1,
        (j) => Offset(
          -pageOverlap + (width + pageOverlap * 2) * i / divisions,
          -pageOverlap + (height + pageOverlap * 2) * j / divisions,
        ),
      ),
    );

    List<Offset> clip(Offset a, Offset b, Offset c) {
      final polygon = <Offset>[a, b, c];
      final out = <Offset>[];
      for (var i = 0; i < polygon.length; i++) {
        final current = polygon[i];
        final previous = polygon[(i - 1 + polygon.length) % polygon.length];
        final currentSide = -_signedDistance(current, clipOrigin, normal);
        final previousSide = -_signedDistance(previous, clipOrigin, normal);
        if (currentSide >= 0) {
          if (previousSide < 0) {
            out.add(
              _intersect(
                previous,
                current,
                clipOrigin,
                Offset(-normal.dx, -normal.dy),
              ),
            );
          }
          out.add(current);
        } else if (previousSide >= 0) {
          out.add(
            _intersect(
              previous,
              current,
              clipOrigin,
              Offset(-normal.dx, -normal.dy),
            ),
          );
        }
      }
      return out;
    }

    void addTriangle(List<Offset> source, {required bool front}) {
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
            backColors: [a.backColor, b.backColor, c.backColor],
            backShades: [
              a.backShadeColor,
              b.backShadeColor,
              c.backShadeColor,
            ],
            front: front,
            uvs: [a.uv, b.uv, c.uv],
            depth: (a.depth + b.depth + c.depth) / 3,
          ),
        );
      }
    }

    final frontTurns = (math.pi / 2 / angleStep).ceil();
    final frontLimit = step > _epsilon ? frontTurns * step : 0.0;

    void splitAndAdd(List<Offset> source) {
      if (source.length < 3) {
        return;
      }
      if (frontLimit <= 0) {
        addTriangle(source, front: false);
        return;
      }
      var minS = double.infinity;
      var maxS = -double.infinity;
      for (final p in source) {
        final s = -_signedDistance(p, mid, normal);
        if (s < minS) {
          minS = s;
        }
        if (s > maxS) {
          maxS = s;
        }
      }
      if (maxS <= frontLimit) {
        addTriangle(source, front: true);
        return;
      }
      if (minS >= frontLimit) {
        addTriangle(source, front: false);
        return;
      }
      final reversed = Offset(-normal.dx, -normal.dy);
      final front = _clipHalfPlane(
        source,
        mid - normal * frontLimit,
        normal,
      );
      if (front.length >= 3) {
        addTriangle(front, front: true);
      }
      final high = _clipHalfPlane(
        source,
        mid - normal * frontLimit,
        reversed,
      );
      if (high.length >= 3) {
        addTriangle(high, front: false);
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
        if (s00 + overlap <= 0 &&
            s10 + overlap <= 0 &&
            s01 + overlap <= 0 &&
            s11 + overlap <= 0) {
          continue;
        }
        splitAndAdd(clip(p00, p10, p11));
        splitAndAdd(clip(p00, p11, p01));
      }
    }

    // Flutter 的 Canvas 没有深度缓冲，按 z 从远到近画，卷起来的部分
    // 才能压在平铺页面上。
    triangles.sort((a, b) => a.depth.compareTo(b.depth));
    final positions = <Offset>[];
    final colors = <Color>[];
    final shades = <Color>[];
    final backColors = <Color>[];
    final backShades = <Color>[];
    final faces = <bool>[];
    final uvs = <Offset>[];
    for (final triangle in triangles) {
      positions.addAll(triangle.positions);
      colors.addAll(triangle.colors);
      shades.addAll(triangle.shades);
      backColors.addAll(triangle.backColors);
      backShades.addAll(triangle.backShades);
      faces.add(triangle.front);
      uvs.addAll(triangle.uvs);
    }
    final pagePolygon = <Offset>[
      Offset.zero,
      Offset(width, 0),
      Offset(width, height),
      Offset(0, height),
    ];
    var backRegion = pagePolygon;
    if (frontLimit > 0) {
      backRegion = _clipHalfPlane(
        pagePolygon,
        mid - normal * frontLimit,
        Offset(-normal.dx, -normal.dy),
      );
    }
    final shadowOutline = <Offset>[];
    if (backRegion.length >= 3) {
      const samplesPerEdge = 16;
      for (var i = 0; i < backRegion.length; i++) {
        final a = backRegion[i];
        final b = backRegion[(i + 1) % backRegion.length];
        for (var k = 0; k < samplesPerEdge; k++) {
          final p = Offset.lerp(a, b, k / samplesPerEdge)!;
          shadowOutline.add(project(p).position);
        }
      }
    }
    return _CurlMeshData(
      positions: positions,
      colors: colors,
      shades: shades,
      backColors: backColors,
      backShades: backShades,
      faces: faces,
      uvs: uvs,
      shadowOutline: shadowOutline,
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

/// 画纸卷：正面用旧页贴图（能看到正文），背面用纸张纹理（不显示正文），
/// 然后按折线角度把纸背压暗。网格下方再画一层随纸卷移动的柔和阴影。
class CornerCurlMeshPainter extends CustomPainter {
  final List<Offset> positions;
  final List<Color> colors;
  final List<Color> shadeColors;
  final List<Color> backColors;
  final List<Color> backShadeColors;
  final List<Offset> textureCoordinates;
  final List<bool> faces;
  final ui.Image? texture;
  final Offset shadowOffset;
  final double shadowOpacity;
  final Offset normal;
  final Offset mid;
  final Path flatRegion;
  final List<Offset> shadowOutline;

  const CornerCurlMeshPainter({
    required this.positions,
    required this.colors,
    required this.shadeColors,
    required this.backColors,
    required this.backShadeColors,
    required this.textureCoordinates,
    required this.faces,
    required this.texture,
    required this.shadowOffset,
    required this.shadowOpacity,
    required this.normal,
    required this.mid,
    required this.flatRegion,
    required this.shadowOutline,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (positions.isEmpty ||
        positions.length % 3 != 0 ||
        faces.length * 3 != positions.length) {
      return;
    }

    _paintShadow(canvas, size);
    _paintMesh(canvas);
    _paintOldPageShadow(canvas);
  }

  void _paintShadow(Canvas canvas, Size size) {
    if (shadowOpacity <= 0.001 || shadowOutline.length < 3) {
      return;
    }
    final path = Path();
    path.moveTo(shadowOutline.first.dx, shadowOutline.first.dy);
    for (var i = 1; i < shadowOutline.length; i++) {
      path.lineTo(shadowOutline[i].dx, shadowOutline[i].dy);
    }
    path.close();

    // 长边 + 两条直角边：只沿真实纸背三角的边界画窄阴影带。
    canvas.save();
    canvas.translate(shadowOffset.dx, shadowOffset.dy);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.black.withValues(
          alpha: (shadowOpacity * 1.45).clamp(0.0, 0.70).toDouble(),
        )
        ..maskFilter = const ui.MaskFilter.blur(
          ui.BlurStyle.normal,
          9,
        ),
    );
    canvas.restore();
  }

  void _paintOldPageShadow(Canvas canvas) {
    if (shadowOpacity <= 0.001 || shadowOutline.length < 3) {
      return;
    }
    final path = Path();
    path.moveTo(shadowOutline.first.dx, shadowOutline.first.dy);
    for (var i = 1; i < shadowOutline.length; i++) {
      path.lineTo(shadowOutline[i].dx, shadowOutline[i].dy);
    }
    path.close();
    // 本页（有字旧页）上的三角投影，画在纸背之后，不能被不透明纸背盖掉。
    canvas.save();
    // 不把旧页投影压到掀起的纸背上：只留纸背外侧的旧页区域。
    final oldClip = Path.combine(
      ui.PathOperation.difference,
      flatRegion,
      path,
    );
    canvas.clipPath(oldClip);
    final center = path.getBounds().center;
    final oldShadow = Path();
    for (var i = 0; i < shadowOutline.length; i++) {
      final p = shadowOutline[i];
      final scaled = Offset(
        center.dx + (p.dx - center.dx) * 1.12 + normal.dx * 8,
        center.dy + (p.dy - center.dy) * 1.12 + normal.dy * 8,
      );
      if (i == 0) {
        oldShadow.moveTo(scaled.dx, scaled.dy);
      } else {
        oldShadow.lineTo(scaled.dx, scaled.dy);
      }
    }
    oldShadow.close();
    final gradient = ui.Gradient.linear(
      mid,
      mid + normal * 150,
      [
        Colors.black.withValues(
          alpha: (shadowOpacity * 1.55).clamp(0.0, 0.68).toDouble(),
        ),
        Colors.black.withValues(alpha: 0),
      ],
      [0.0, 1.0],
    );
    canvas.drawPath(
      oldShadow,
      Paint()
        ..shader = gradient
        ..maskFilter = const ui.MaskFilter.blur(
          ui.BlurStyle.normal,
          18,
        ),
    );
    canvas.restore();
  }

  void _paintMesh(Canvas canvas) {
    if (colors.length != positions.length ||
        shadeColors.length != positions.length ||
        backColors.length != positions.length ||
        backShadeColors.length != positions.length ||
        textureCoordinates.length != positions.length) {
      return;
    }
    final atlas = texture;
    final halfHeight = atlas == null ? 0.0 : atlas.height / 2;
    final selectedColors = <Color>[];
    final selectedShades = <Color>[];
    final mappedUvs = <Offset>[];
    for (var i = 0; i < faces.length; i++) {
      final front = faces[i];
      for (var k = 0; k < 3; k++) {
        final index = i * 3 + k;
        selectedColors.add(front ? colors[index] : backColors[index]);
        selectedShades.add(
          front ? shadeColors[index] : backShadeColors[index],
        );
        if (atlas != null) {
          final uv = textureCoordinates[index];
          mappedUvs.add(
            Offset(
              uv.dx * atlas.width,
              (front ? 0.0 : halfHeight) + uv.dy * halfHeight,
            ),
          );
        }
      }
    }
    if (atlas != null) {
      // 纸背图集若带透明，翻起的三角会透出下面旧页文字（高光透明区）。
      // 先在纸背三角下垫一层完全不透明的纸色。
      final backPositions = <Offset>[];
      final backSolidColors = <Color>[];
      for (var i = 0; i < faces.length; i++) {
        if (faces[i]) {
          continue;
        }
        for (var k = 0; k < 3; k++) {
          final index = i * 3 + k;
          backPositions.add(positions[index]);
          backSolidColors.add(selectedColors[index]);
        }
      }
      if (backPositions.isNotEmpty) {
        canvas.drawVertices(
          ui.Vertices(
            ui.VertexMode.triangles,
            backPositions,
            colors: backSolidColors,
          ),
          BlendMode.srcOver,
          Paint(),
        );
      }
      final vertices = ui.Vertices(
        ui.VertexMode.triangles,
        positions,
        textureCoordinates: mappedUvs,
        colors: selectedShades,
      );
      final shader = ui.ImageShader(
        atlas,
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
        colors: selectedColors,
      );
      canvas.drawVertices(
        vertices,
        BlendMode.srcOver,
        Paint(),
      );
    }
  }

  @override
  bool shouldRepaint(CornerCurlMeshPainter oldDelegate) {
    return oldDelegate.positions != positions ||
        oldDelegate.colors != colors ||
        oldDelegate.shadeColors != shadeColors ||
        oldDelegate.backColors != backColors ||
        oldDelegate.backShadeColors != backShadeColors ||
        oldDelegate.textureCoordinates != textureCoordinates ||
        oldDelegate.faces != faces ||
        oldDelegate.texture != texture ||
        oldDelegate.shadowOffset != shadowOffset ||
        oldDelegate.shadowOpacity != shadowOpacity;
  }
}
