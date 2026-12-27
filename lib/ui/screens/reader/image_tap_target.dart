import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// 图片单击检测。
///
/// 使用 raw [Listener] 而不是 GestureDetector：阅读页开启文字选择后，外层的
/// SelectionArea/TapAwareSelection 会参与点击手势竞争，图片上的 GestureDetector
/// 可能输掉，表现为关闭“长按图片全屏查看”后单击图片仍然没有反应。
/// Listener 只观察原始指针事件，不参与手势竞争，单击抬手时仍能可靠触发。
class ImageTapTarget extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const ImageTapTarget({
    super.key,
    required this.child,
    this.onTap,
  });

  @override
  State<ImageTapTarget> createState() => _ImageTapTargetState();
}

class _ImageTapTargetState extends State<ImageTapTarget> {
  Offset? _downPosition;
  Duration? _downTime;

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) {
      return widget.child;
    }
    return Listener(
      behavior: HitTestBehavior.deferToChild,
      onPointerDown: (event) {
        _downPosition = event.position;
        _downTime = event.timeStamp;
      },
      onPointerUp: (event) {
        final down = _downPosition;
        final downTime = _downTime;
        _downPosition = null;
        _downTime = null;
        if (down == null || widget.onTap == null) {
          return;
        }
        if ((event.position - down).distance > 12) {
          return;
        }
        if (downTime != null &&
            event.timeStamp - downTime >= kLongPressTimeout) {
          return;
        }
        widget.onTap!();
      },
      onPointerCancel: (_) {
        _downPosition = null;
        _downTime = null;
      },
      child: widget.child,
    );
  }
}
