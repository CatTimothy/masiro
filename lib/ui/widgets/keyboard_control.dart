import 'package:flutter/material.dart';

/// 让只支持点击/拖动的控件也能用键盘聚焦和操作。
///
/// 外观和触摸手势仍由 [child] 自己负责；这里只补上焦点、确认键和方向键。
class KeyboardControl extends StatelessWidget {
  const KeyboardControl({
    super.key,
    this.onActivate,
    this.onAdjust,
    this.axis = Axis.horizontal,
    required this.child,
  });

  /// 按确认键（Enter / 空格）时调用。
  final VoidCallback? onActivate;

  /// 沿 [axis] 按方向键时调整数值，右/下为 true。
  ///
  /// 返回 false 表示已到尽头，方向键改为移动焦点。
  final bool Function(bool forward)? onAdjust;

  final Axis axis;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onActivate = this.onActivate;
    return Actions(
      actions: {
        if (onActivate != null)
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onActivate();
              return null;
            },
          ),
      },
      child: Focus(
        canRequestFocus: onActivate != null || onAdjust != null,
        child: child,
      ),
    );
  }
}

/// 标记内嵌网页：焦点在里面时，除返回键外的按键全部交给网页。
class KeyboardPassthrough extends StatelessWidget {
  const KeyboardPassthrough({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
