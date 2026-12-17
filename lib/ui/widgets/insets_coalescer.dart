import 'dart:async';

import 'package:flutter/material.dart';

/// 把键盘 insets 的「逐帧变化」合并成「稳定后再应用一次」。
///
/// 安卓输入法弹出/收起会连续几十帧改 viewInsets，每帧都会触发依赖它的
/// 页面重建（评论弹窗、搜索弹窗、底下较重的页面），在低端机上表现为
/// 收起键盘时卡一下。这里把中间帧丢掉，只在数值稳定 60ms 后应用最终值。
class InsetsCoalescer extends StatefulWidget {
  final Widget child;

  const InsetsCoalescer({super.key, required this.child});

  @override
  State<InsetsCoalescer> createState() => _InsetsCoalescerState();
}

class _InsetsCoalescerState extends State<InsetsCoalescer> {
  EdgeInsets _insets = EdgeInsets.zero;
  EdgeInsets? _pending;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final incoming = MediaQuery.viewInsetsOf(context);
    if (incoming == _insets) {
      return;
    }
    if (_pending != incoming) {
      _pending = incoming;
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 60), () {
        final next = _pending;
        if (next == null || !mounted) {
          return;
        }
        setState(() => _insets = next);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.viewInsets == _insets) {
      return widget.child;
    }
    return MediaQuery(
      data: media.copyWith(viewInsets: _insets),
      child: widget.child,
    );
  }
}
