import 'package:flutter/material.dart';

/// 阴影贴在哪一侧。
enum TurnEdgeSide {
  /// 页面左边缘，深色在右侧（贴着页面），向左淡出。
  left,

  /// 页面右边缘，深色在左侧（贴着页面），向右淡出。
  right,

  /// 两页相接的缝，深色在中间，向两侧淡出。
  seam,
}

/// 翻页时页面边缘的阴影信息。
class TurnEdge {
  /// 页面边缘在屏幕上的 x（seam 时是缝的位置）。
  final double? edgeX;

  /// 0（静止）~ 1（翻到底）。
  final double alpha;

  final TurnEdgeSide side;

  const TurnEdge({
    this.edgeX,
    this.alpha = 0,
    this.side = TurnEdgeSide.left,
  });

  static const none = TurnEdge();
}

/// 全局：翻页组件写入，阅读页据此在「整屏层」画页边阴影。
final ValueNotifier<TurnEdge> turnEdgeNotifier =
    ValueNotifier<TurnEdge>(TurnEdge.none);

/// 整屏页边阴影：只画竖边（页边一条），不带上下边。
class PageEdgeShadow extends StatelessWidget {
  const PageEdgeShadow({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<TurnEdge>(
        valueListenable: turnEdgeNotifier,
        builder: (context, edge, _) {
          if (edge.alpha <= 0.01 || edge.edgeX == null) {
            return const SizedBox.shrink();
          }
          return CustomPaint(
            size: Size.infinite,
            painter: _EdgePainter(edge: edge),
          );
        },
      ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  final TurnEdge edge;

  _EdgePainter({required this.edge});

  @override
  void paint(Canvas canvas, Size size) {
    final x = edge.edgeX;
    if (x == null) {
      return;
    }
    // 页边阴影宽度：越靠近页面越深
    const w = 22.0;
    final a = (0.62 * edge.alpha).clamp(0.0, 0.85);
    final dark = Colors.black.withValues(alpha: a);
    final clear = Colors.black.withValues(alpha: 0);
    final paint = Paint();

    switch (edge.side) {
      case TurnEdgeSide.left:
        // [x-w, x]：右端（贴页面）最深，向左淡出
        final rect = Rect.fromLTWH(
          (x - w).clamp(0.0, size.width),
          0,
          w,
          size.height,
        );
        paint.shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [clear, dark],
        ).createShader(rect);
        canvas.drawRect(rect, paint);
      case TurnEdgeSide.right:
        // [x, x+w]：左端（贴页面）最深，向右淡出
        final rect = Rect.fromLTWH(
          x.clamp(0.0, size.width),
          0,
          w,
          size.height,
        );
        paint.shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [dark, clear],
        ).createShader(rect);
        canvas.drawRect(rect, paint);
      case TurnEdgeSide.seam:
        // 缝两侧都压深，模拟两页贴在一起
        final rect = Rect.fromLTWH(
          (x - w / 2).clamp(0.0, size.width),
          0,
          w,
          size.height,
        );
        paint.shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [clear, dark, clear],
          stops: const [0, 0.5, 1],
        ).createShader(rect);
        canvas.drawRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.edge.alpha != edge.alpha ||
      old.edge.edgeX != edge.edgeX ||
      old.edge.side != edge.side;
}
