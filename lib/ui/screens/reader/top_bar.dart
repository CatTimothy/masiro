import 'package:flutter/material.dart';
import 'package:masiro/misc/motion.dart';

const Duration _duration = Duration(milliseconds: 500);
const Curve _curve = Curves.fastOutSlowIn;

class TopBar extends StatelessWidget {
  final String title;
  final bool isVisible;

  /// 顶栏底色（纸张生效时由阅读页传入）。
  final Color? backgroundColor;

  /// 顶栏文字/图标颜色。
  final Color? foregroundColor;

  final void Function() onNavigateBack;

  /// 文内搜索（放大镜），null 时不显示。
  final VoidCallback? onSearch;

  const TopBar({
    super.key,
    required this.title,
    required this.isVisible,
    this.backgroundColor,
    this.foregroundColor,
    required this.onNavigateBack,
    this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    final double statusBarHeight = MediaQuery.of(context).padding.top;
    return AnimatedPositioned(
      left: 0,
      right: 0,
      top: isVisible ? 0.0 : -(kToolbarHeight + statusBarHeight),
      duration: motionDuration(context, _duration),
      curve: _curve,
      child: AppBar(
        // 内容滚到底部时不要变深（Material 3 的 scrolledUnderElevation 会加深背景）。
        scrolledUnderElevation: 0,
        backgroundColor:
            backgroundColor ?? Theme.of(context).colorScheme.surface,
        foregroundColor: foregroundColor,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          onPressed: onNavigateBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(title),
        actions: [
          if (onSearch != null)
            IconButton(
              tooltip: '文内搜索',
              onPressed: onSearch,
              icon: const Icon(Icons.search_rounded),
            ),
        ],
      ),
    );
  }
}
