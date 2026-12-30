import 'package:flutter/material.dart';

/// 阅读进度条（左右与上下共用同一套绘制，保证样式统一）：
/// 一条两头圆角的粗线，内部均匀分布小圆点，圆点直径小于线粗，
/// 右侧/末端有可拖动的圆形滑块。
class ReaderProgressBar extends StatefulWidget {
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

  /// 前景色（轨道/圆点/滑块），null 用主题色。
  final Color? color;

  const ReaderProgressBar({
    super.key,
    required this.ratio,
    required this.onChanged,
    required this.onChangeEnd,
    this.dotCount = 32,
    this.thickness = 12,
    this.color,
  });

  @override
  State<ReaderProgressBar> createState() => _ReaderProgressBarState();
}

class _ReaderProgressBarState extends State<ReaderProgressBar> {
  /// 拖动过程中的临时比例，松手时用它跳转（而不是父级还没更新的旧值）。
  double? _dragRatio;

  double get _ratio => (_dragRatio ?? widget.ratio).clamp(0.0, 1.0);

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
          final value = (local.dx / width).clamp(0.0, 1.0);
          setState(() => _dragRatio = value);
          widget.onChanged(value);
        }

        void finish() {
          final value = _ratio;
          widget.onChangeEnd(value);
          setState(() => _dragRatio = null);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => update(details.localPosition),
          onHorizontalDragStart: (details) => update(details.localPosition),
          onHorizontalDragUpdate: (details) => update(details.localPosition),
          onHorizontalDragEnd: (_) => finish(),
          onTapUp: (_) => finish(),
          child: SizedBox(
            height: widget.thickness + 12,
            width: width,
            child: CustomPaint(
              painter: _ReaderProgressPainter(
                ratio: _ratio,
                dotCount: widget.dotCount,
                thickness: widget.thickness,
                trackColor: (widget.color ?? colorScheme.onSurface)
                    .withValues(alpha: 0.12),
                fillColor: widget.color ?? colorScheme.primary,
                dotColor: (widget.color ?? colorScheme.onSurface)
                    .withValues(alpha: 0.28),
                activeDotColor:
                    (widget.color ?? colorScheme.onPrimary).withValues(alpha: 0.9),
                thumbColor: widget.color ?? colorScheme.primary,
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
    // 只有一页时没有间距，除以 0 会得到 NaN 坐标。
    final step = dotCount > 1 ? usable / (dotCount - 1) : 0.0;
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
