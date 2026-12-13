import 'package:flutter/material.dart';

/// 翻页时页面边缘的阴影信息。
class TurnEdge {
  /// 竖直阴影的 x（页面边缘），null 表示没有。
  final double? edgeX;

  /// 0（静止）~ 1（翻到底）。
  final double alpha;

  const TurnEdge({this.edgeX, this.alpha = 0});

  static const none = TurnEdge();
}

/// 全局：翻页组件写入，阅读页据此在「整屏层」画页边阴影。
/// 画在阅读页最上层，所以不会被时间栏/底部信息栏挡住。
final ValueNotifier<TurnEdge> turnEdgeNotifier =
    ValueNotifier<TurnEdge>(TurnEdge.none);

/// 整屏页边阴影：上 / 下 + 竖边（按翻页方向）。
class PageEdgeShadow extends StatelessWidget {
  const PageEdgeShadow({super.key});

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return IgnorePointer(
      child: ValueListenableBuilder<TurnEdge>(
        valueListenable: turnEdgeNotifier,
        builder: (context, edge, _) {
          if (edge.alpha <= 0.01) {
            return const SizedBox.shrink();
          }
          return CustomPaint(
            size: Size.infinite,
            painter: _EdgePainter(
              edge: edge,
              top: padding.top,
              bottom: padding.bottom,
            ),
          );
        },
      ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  final TurnEdge edge;
  final double top;
  final double bottom;

  _EdgePainter({required this.edge, required this.top, required this.bottom});

  @override
  void paint(Canvas canvas, Size size) {
    const w = 14.0;
    final a = (0.30 * edge.alpha).clamp(0.0, 1.0);
    final paint = Paint();
    void fill(Rect rect, Alignment from, Alignment to) {
      paint.shader = LinearGradient(
        begin: from,
        end: to,
        colors: [Colors.black.withValues(alpha: a), Colors.black.withValues(alpha: 0)],
      ).createShader(rect);
      canvas.drawRect(rect, paint);
    }

    // 上边（从安全区顶部往下淡出）
    fill(
      Rect.fromLTWH(0, top, size.width, w),
      Alignment.topCenter,
      Alignment.bottomCenter,
    );
    // 下边
    fill(
      Rect.fromLTWH(0, size.height - bottom - w, size.width, w),
      Alignment.bottomCenter,
      Alignment.topCenter,
    );
    // 竖边
    final x = edge.edgeX;
    if (x != null) {
      final left = (x - w).clamp(0.0, size.width - w);
      fill(
        Rect.fromLTWH(left, top, w, size.height - top - bottom),
        Alignment.centerLeft,
        Alignment.centerRight,
      );
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.edge.alpha != edge.alpha ||
      old.edge.edgeX != edge.edgeX ||
      old.top != top ||
      old.bottom != bottom;
}
