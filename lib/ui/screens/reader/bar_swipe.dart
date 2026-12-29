import 'package:flutter/material.dart';

/// 顶栏上滑 / 底栏下滑收起顶栏和底栏。
class BarSwipeCollapse extends StatefulWidget {
  const BarSwipeCollapse({
    super.key,
    required this.child,
    required this.up,
    this.onCollapse,
  });

  final Widget child;
  final bool up;
  final VoidCallback? onCollapse;

  @override
  State<BarSwipeCollapse> createState() => _BarSwipeCollapseState();
}

class _BarSwipeCollapseState extends State<BarSwipeCollapse> {
  double _distance = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) => _distance = 0,
      onVerticalDragUpdate: (details) => _distance += details.primaryDelta ?? 0,
      onVerticalDragEnd: (_) {
        final distance = _distance;
        _distance = 0;
        if (widget.up ? distance < -32 : distance > 32) {
          widget.onCollapse?.call();
        }
      },
      child: widget.child,
    );
  }
}
