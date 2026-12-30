import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';

/// 正文图片的打开手势：长按打开，或关闭“长按图片全屏查看”后单击打开。
///
/// 图片页会被 PageView 的正文缓存复用，设置切换时不一定重新构建整页。
/// 这里直接监听全局 notifier，保证当前已显示的图片页立即切换手势。
class ReaderImageGesture extends StatelessWidget {
  final Widget child;
  final VoidCallback? onOpen;

  const ReaderImageGesture({
    super.key,
    required this.child,
    this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: readerLongPressImageNotifier,
      builder: (context, longPress, _) {
        final open = onOpen;
        return KeyboardControl(
          onActivate: open,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: longPress || open == null ? null : open,
            onLongPress: !longPress || open == null ? null : open,
            child: child,
          ),
        );
      },
    );
  }
}
