import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/ui/screens/reader/bar_swipe.dart';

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

  /// 打开小说详情，null 时不显示。
  final VoidCallback? onNovelDetail;

  /// 听书开关，null 时不显示；长按进入听书设置。
  final VoidCallback? onTts;
  final VoidCallback? onTtsLongPress;
  final bool ttsActive;

  /// 按住顶栏向上滑时收起顶栏和底栏。
  final VoidCallback? onCollapse;

  const TopBar({
    super.key,
    required this.title,
    required this.isVisible,
    this.backgroundColor,
    this.foregroundColor,
    required this.onNavigateBack,
    this.onSearch,
    this.onNovelDetail,
    this.onTts,
    this.onTtsLongPress,
    this.ttsActive = false,
    this.onCollapse,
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
      child: BarSwipeCollapse(
        up: true,
        onCollapse: onCollapse,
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
          if (onTts != null)
            Semantics(
              button: true,
              label: ttsActive ? '停止听书' : '开始听书',
              hint: '长按进入听书设置',
              child: InkResponse(
                onTap: onTts,
                onLongPress: onTtsLongPress,
                radius: 24,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    ttsActive
                        ? Icons.headphones_rounded
                        : Icons.headphones_outlined,
                    color: ttsActive
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                ),
              ),
            ),
          if (onSearch != null)
            IconButton(
              tooltip: '文内搜索',
              onPressed: onSearch,
              icon: const Icon(Icons.search_rounded),
            ),
          if (onNovelDetail != null)
            IconButton(
              tooltip: context.localizations().readerOpenNovelDetail,
              onPressed: onNovelDetail,
              icon: const Icon(Icons.menu_book_rounded),
            ),
        ],
      ),
      ),
    );
  }
}
