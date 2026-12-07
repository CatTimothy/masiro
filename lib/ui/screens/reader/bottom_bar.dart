import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';

const Duration _duration = Duration(milliseconds: 500);
const Curve _curve = Curves.fastOutSlowIn;

const bottomBarHeight = kToolbarHeight;

class BottomBar extends StatelessWidget {
  final bool isVisible;
  final int? prevChapterId;
  final int? nextChapterId;

  final void Function(int chapterId) onNavigateTo;
  final void Function() onSettingsClicked;
  final void Function() onCommentClicked;

  const BottomBar({
    super.key,
    required this.isVisible,
    this.prevChapterId,
    this.nextChapterId,
    required this.onNavigateTo,
    required this.onSettingsClicked,
    required this.onCommentClicked,
  });

  @override
  Widget build(BuildContext context) {
    const horizontalPadding = 8.0;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final theme = context.theme();
    // 与阅读页顶栏 / safe area 保持同一个浅色，避免底部颜色更深一截。
    // 明确用不透明的 surface：收起动画期间不能透出下面的文字。
    final backgroundColor = theme.colorScheme.surface;

    return AnimatedPositioned(
      left: 0,
      right: 0,
      bottom: isVisible ? 0.0 : -(bottomBarHeight + bottomPadding),
      duration: _duration,
      curve: _curve,
      child: Container(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        ),
        height: bottomBarHeight,
        padding: EdgeInsets.only(
          bottom: bottomPadding,
          left: horizontalPadding,
          right: horizontalPadding,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: prevChapterId == null
                  ? null
                  : () => onNavigateTo(prevChapterId!),
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            IconButton(
              onPressed: onSettingsClicked,
              icon: const Icon(Icons.settings_rounded),
            ),
            IconButton(
              onPressed: onCommentClicked,
              icon: const Icon(Icons.comment),
            ),
            IconButton(
              onPressed: nextChapterId == null
                  ? null
                  : () => onNavigateTo(nextChapterId!),
              icon: const Icon(Icons.skip_next_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
