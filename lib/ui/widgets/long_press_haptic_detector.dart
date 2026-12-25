import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:masiro/misc/desktop_shortcut.dart';
import 'package:masiro/misc/platform.dart';

/// 鸿蒙上所有按钮长按统一走这里。
///
/// Flutter 的 IconButton/Tooltip 在 Android 上会通过 Feedback 触发长按反馈，
/// 但鸿蒙引擎没有实际震动；这里用原始指针事件兜底，不依赖按钮是否注册了
/// onLongPress，因此底栏、消息、搜索等所有可长按的位置都能震。
class LongPressHapticDetector extends StatefulWidget {
  const LongPressHapticDetector({super.key, required this.child});

  final Widget child;

  @override
  State<LongPressHapticDetector> createState() => _LongPressHapticDetectorState();
}

class _LongPressHapticDetectorState extends State<LongPressHapticDetector> {
  Timer? _timer;
  Offset? _downPosition;
  int _pointerCount = 0;

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
    _downPosition = null;
    _pointerCount = 0;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!isOhos) {
      return;
    }
    _pointerCount++;
    if (_pointerCount > 1) {
      _cancel();
      return;
    }
    _downPosition = event.position;
    _timer?.cancel();
    _timer = Timer(kLongPressTimeout, _trigger);
  }

  void _onPointerMove(PointerMoveEvent event) {
    final start = _downPosition;
    if (start != null && (event.position - start).distance > kTouchSlop) {
      _cancel();
    }
  }

  void _trigger() {
    _timer = null;
    _downPosition = null;
    _pointerCount = 0;
    if (isOhos) {
      unawaited(vibrateShortcutHaptic());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isOhos) {
      return widget.child;
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: (_) => _cancel(),
      onPointerCancel: (_) => _cancel(),
      child: widget.child,
    );
  }
}
