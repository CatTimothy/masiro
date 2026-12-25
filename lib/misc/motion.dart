import 'package:flutter/material.dart';

/// 当前是否应关闭动画：应用内「无动画模式」或系统「减少动态效果」。
///
/// App 根部会把应用内开关合并进 `MediaQuery.disableAnimations`，
/// 所以这里只需读 MediaQuery。
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// 无动画时返回 [Duration.zero]，否则返回 [duration]。
Duration motionDuration(BuildContext context, Duration duration) =>
    reduceMotionOf(context) ? Duration.zero : duration;

/// 不带任何动画的页面转场。
class NoTransitionsBuilder extends PageTransitionsBuilder {
  const NoTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }
}

const _noTransitionsTheme = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: NoTransitionsBuilder(),
    TargetPlatform.iOS: NoTransitionsBuilder(),
    TargetPlatform.linux: NoTransitionsBuilder(),
    TargetPlatform.macOS: NoTransitionsBuilder(),
    TargetPlatform.windows: NoTransitionsBuilder(),
    TargetPlatform.fuchsia: NoTransitionsBuilder(),
  },
);

/// 无动画模式下用的页面转场主题；否则返回 `null` 走默认。
PageTransitionsTheme? pageTransitionsThemeFor({required bool reduceMotion}) =>
    reduceMotion ? _noTransitionsTheme : null;

extension MotionScrollController on ScrollController {
  /// 无动画模式下直接跳转，否则平滑滚动。
  Future<void> animateOrJumpTo(
    BuildContext context,
    double offset, {
    required Duration duration,
    required Curve curve,
  }) {
    if (reduceMotionOf(context)) {
      jumpTo(offset);
      return Future<void>.value();
    }
    return animateTo(offset, duration: duration, curve: curve);
  }
}
