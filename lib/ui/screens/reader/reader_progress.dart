import 'package:flutter/material.dart';

/// 阅读进度条（左右与上下共用同一套绘制，保证样式统一）：
/// 一条两头圆角的粗线，内部均匀分布小圆点，圆点直径小于线粗，
/// 右侧/末端有可拖动的圆形滑块。
class ReaderProgressBar extends StatelessWidget {
  /// 0~1。
  final double ratio;

  /// 拖动过程中回调（只更新显示，不一定要立即跳转）。
  final ValueChanged<double> onChanged;

  /// 松手时回调。
  final ValueChanged<double> onChangeEnd;

  /// 内部小圆点数量。
  final int dotCount;

  /// 轨道粗细。
  final double thickness;

  const ReaderProgressBar({
    super.key,
    required this.ratio,
    required this.onChanged,
    required this.onChangeEnd,
    this.dotCount = 32,
    this.thickness = 12,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        void update(Offset local) {
          if (width <= 0) {
            return;
          }
          onChanged((local.dx / width).clamp(0.0, 1.0));
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => update(details.localPosition),
          onHorizontalDragStart: (details) => update(details.localPosition),
          onHorizontalDragUpdate: (details) => update(details.localPosition),
          onHorizontalDragEnd: (_) => onChangeEnd(ratio),
          onTapUp: (_) => onChangeEnd(ratio),
          child: SizedBox(
            height: thickness + 12,
            width: width,
            child: CustomPaint(
              painter: _ReaderProgressPainter(
                ratio: ratio.clamp(0.0, 1.0),
                dotCount: dotCount,
                thickness: thickness,
                trackColor: colorScheme.onSurface.withValues(alpha: 0.12),
                fillColor: colorScheme.primary,
                dotColor: colorScheme.onSurface.withValues(alpha: 0.28),
                activeDotColor: colorScheme.onPrimary.withValues(alpha: 0.9),
                thumbColor: colorScheme.primary,
                thumbBorderColor: colorScheme.surface,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReaderProgressPainter extends CustomPainter {
  final double ratio;
  final int dotCount;
  final double thickness;
  final Color trackColor;
  final Color fillColor;
  final Color dotColor;
  final Color activeDotColor;
  final Color thumbColor;
  final Color thumbBorderColor;

  _ReaderProgressPainter({
    required this.ratio,
    required this.dotCount,
    required this.thickness,
    required this.trackColor,
    required this.fillColor,
    required this.dotColor,
    required this.activeDotColor,
    required this.thumbColor,
    required this.thumbBorderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final radius = thickness / 2;
    const left = 0.0;
    final right = size.width;

    final trackPaint = Paint()..color = trackColor;
    canvas.drawRRect(
      RRect.fromLTRBR(
        left,
        centerY - radius,
        right,
        centerY + radius,
        Radius.circular(radius),
      ),
      trackPaint,
    );

    final filledWidth = size.width * ratio;
    if (filledWidth > 0) {
      final fillPaint = Paint()..color = fillColor;
      canvas.drawRRect(
        RRect.fromLTRBR(
          left,
          centerY - radius,
          left + filledWidth,
          centerY + radius,
          Radius.circular(radius),
        ),
        fillPaint,
      );
    }

    // 内部小圆点：直径小于轨道粗细；两端向内收缩，避免超出圆角。
    final dotRadius = (thickness * 0.18).clamp(1.0, 3.0);
    final inset = radius + 1;
    final usable = (size.width - inset * 2).clamp(1.0, double.infinity);
    final step = usable / (dotCount - 1);
    for (var i = 0; i < dotCount; i++) {
      final x = inset + i * step;
      if (x < 0 || x > size.width) {
        continue;
      }
      final isActive = x <= filledWidth;
      final paint = Paint()..color = isActive ? activeDotColor : dotColor;
      canvas.drawCircle(Offset(x, centerY), dotRadius, paint);
    }

    // 可拖动滑块：比轨道更大，带背景色描边，且始终限制在轨道范围内。
    final thumbRadius = radius + 3;
    final thumbX = (size.width * ratio).clamp(
      thumbRadius,
      (size.width - thumbRadius).clamp(thumbRadius, double.infinity),
    );
    canvas.drawCircle(
      Offset(thumbX, centerY),
      thumbRadius + 1.5,
      Paint()..color = thumbBorderColor,
    );
    canvas.drawCircle(
      Offset(thumbX, centerY),
      thumbRadius,
      Paint()..color = thumbColor,
    );
  }

  @override
  bool shouldRepaint(covariant _ReaderProgressPainter oldDelegate) {
    return oldDelegate.ratio != ratio ||
        oldDelegate.dotCount != dotCount ||
        oldDelegate.thickness != thickness ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.trackColor != trackColor;
  }
}
