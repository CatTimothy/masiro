import 'package:flutter/material.dart';
import 'package:masiro/misc/motion.dart';

/// 圆形加载指示器：无动画模式下显示静止的圆弧，不再旋转。
class AppLoadingIndicator extends StatelessWidget {
  final double? strokeWidth;
  final Color? color;

  const AppLoadingIndicator({super.key, this.strokeWidth, this.color});

  /// 无动画模式下静止圆弧的长度（占整圆比例）。
  static const staticValue = 0.75;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = reduceMotionOf(context);
    return CircularProgressIndicator(
      value: reduceMotion ? staticValue : null,
      strokeWidth: strokeWidth ?? 4,
      color: color,
    );
  }
}

/// 条形加载指示器：无动画模式下显示静止的整条，不再来回滑动。
class AppLinearLoadingIndicator extends StatelessWidget {
  final double? minHeight;

  const AppLinearLoadingIndicator({super.key, this.minHeight});

  @override
  Widget build(BuildContext context) {
    return LinearProgressIndicator(
      value: reduceMotionOf(context) ? 1 : null,
      minHeight: minHeight,
    );
  }
}
