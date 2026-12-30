import 'package:flutter/material.dart';
import 'package:masiro/misc/motion.dart';

/// 圆形加载指示器：无动画模式下显示静止的沙漏图标。
///
/// 停住不转的圆弧看起来像卡死，墨水屏上也容易被当成进度条。
class AppLoadingIndicator extends StatelessWidget {
  final double? strokeWidth;
  final Color? color;

  const AppLoadingIndicator({super.key, this.strokeWidth, this.color});

  /// 沙漏的默认边长，与 [CircularProgressIndicator] 的默认尺寸一致；
  /// 外层限制得更小时会跟着缩小。
  static const _staticSize = 36.0;

  @override
  Widget build(BuildContext context) {
    if (reduceMotionOf(context)) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Icon(
          Icons.hourglass_empty_rounded,
          size: _staticSize,
          color: color ?? Theme.of(context).colorScheme.primary,
        ),
      );
    }
    return CircularProgressIndicator(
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
