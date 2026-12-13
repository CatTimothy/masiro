import 'package:flutter/material.dart';

/// 翻页时贴在整屏四周的窄阴影（上/下/左/右）。
///
/// 画在阅读页最上层，所以在 SafeArea 之外也能盖到
/// 状态栏、时间栏、底部信息栏和小白条。
class PageEdgeShadow extends StatelessWidget {
  /// 翻页进度：0（静止，不画）~ 1（翻到底，最深）。
  final ValueNotifier<double> progress;

  const PageEdgeShadow({super.key, required this.progress});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (context, t, _) {
          if (t <= 0.01) {
            return const SizedBox.shrink();
          }
          return CustomPaint(
            size: Size.infinite,
            painter: _EdgeShadowPainter(t.clamp(0.0, 1.0)),
          );
        },
      ),
    );
  }
}

class _EdgeShadowPainter extends CustomPainter {
  final double t;

  _EdgeShadowPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    // 页边阴影宽度：手机约 12px
    const width = 14.0;
    final alpha = 0.35 * t;
    final paint = Paint();
    void bar(Rect rect, Alignment from, Alignment to) {
      paint.shader = LinearGradient(
        begin: from,
        end: to,
        colors: [
          Colors.black.withValues(alpha: alpha),
          Colors.black.withValues(alpha: 0),
        ],
      ).createShader(rect);
      canvas.drawRect(rect, paint);
    }

    // 左 / 右
    bar(
      Rect.fromLTWH(0, 0, width, size.height),
      Alignment.centerLeft,
      Alignment.centerRight,
    );
    bar(
      Rect.fromLTWH(size.width - width, 0, width, size.height),
      Alignment.centerRight,
      Alignment.centerLeft,
    );
    // 上 / 下
    bar(
      Rect.fromLTWH(0, 0, size.width, width),
      Alignment.topCenter,
      Alignment.bottomCenter,
    );
    bar(
      Rect.fromLTWH(0, size.height - width, size.width, width),
      Alignment.bottomCenter,
      Alignment.topCenter,
    );
  }

  @override
  bool shouldRepaint(_EdgeShadowPainter oldDelegate) => oldDelegate.t != t;
}
