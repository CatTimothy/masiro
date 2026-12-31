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

/// 新建 `TabController` 时用的切换动画时长。
///
/// 标签控件自己不看无动画设置；这里不建立依赖，可以在 `initState` 里调用。
Duration tabAnimationDuration(BuildContext context) =>
    context.getInheritedWidgetOfExactType<MediaQuery>()?.data.disableAnimations ??
            false
        ? Duration.zero
        : kTabScrollDuration;

/// 内容变多变少时用内置的 [AnimatedSize] 过渡；无动画模式下不套，直接到位。
Widget animatedSize(BuildContext context, Widget child) =>
    reduceMotionOf(context)
        ? child
        : AnimatedSize(
            duration: kThemeAnimationDuration,
            alignment: Alignment.topCenter,
            child: child,
          );

/// 折叠、展开类内置控件的动画；`null` 表示用控件自带的。
AnimationStyle? expansionAnimationStyle(BuildContext context) =>
    reduceMotionOf(context) ? AnimationStyle.noAnimation : null;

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
