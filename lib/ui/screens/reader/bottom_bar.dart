import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/ui/screens/reader/bar_swipe.dart';
import 'package:masiro/ui/screens/reader/reader_progress.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';

const Duration _duration = Duration(milliseconds: 300);
const Curve _curve = Curves.easeOutCubic;

/// 图标行高度。
const bottomBarHeight = kToolbarHeight;

/// 进度条行高度（仅左右翻页模式显示）。
const _progressRowHeight = 40.0;

/// 章节信息行高度。
const _infoRowHeight = 34.0;

class BottomBar extends StatelessWidget {
  final bool isVisible;
  final int? prevChapterId;
  final int? nextChapterId;

  final void Function(int chapterId) onNavigateTo;
  final void Function() onSettingsClicked;
  final void Function() onCommentClicked;

  /// 章节信息与进度条（与底栏是同一块，一起滑入/滑出）。
  final String chapterTitle;
  final int pageIndex;
  final int pageCount;
  final bool showProgress;

  /// 从右往左翻页时，进度条也从右往左走。
  final bool rightToLeft;
  final ValueChanged<int> onSeek;
  final VoidCallback onChapterListClicked;

  /// 底栏底色（纸张生效时由阅读页传入）。
  final Color? backgroundColor;

  /// 底栏文字/图标颜色。
  final Color? foregroundColor;

  /// 按住底栏向下滑时收起顶栏和底栏。
  final VoidCallback? onCollapse;

  const BottomBar({
    super.key,
    required this.isVisible,
    this.backgroundColor,
    this.foregroundColor,
    this.onCollapse,
    this.prevChapterId,
    this.nextChapterId,
    required this.onNavigateTo,
    required this.onSettingsClicked,
    required this.onCommentClicked,
    required this.chapterTitle,
    required this.pageIndex,
    required this.pageCount,
    required this.showProgress,
    this.rightToLeft = false,
    required this.onSeek,
    required this.onChapterListClicked,
  });

  double get _contentHeight =>
      bottomBarHeight +
      _infoRowHeight +
      (showProgress ? _progressRowHeight : 0);

  List<Widget> _buildActionButtons() {
    return [
      IconButton(
        iconSize: 28,
        visualDensity: VisualDensity.compact,
        onPressed:
            prevChapterId == null ? null : () => onNavigateTo(prevChapterId!),
        icon: const Icon(Icons.skip_previous_rounded),
      ),
      IconButton(
        iconSize: 28,
        visualDensity: VisualDensity.compact,
        onPressed: onSettingsClicked,
        icon: const Icon(Icons.settings_rounded),
      ),
      IconButton(
        iconSize: 28,
        visualDensity: VisualDensity.compact,
        onPressed: onCommentClicked,
        icon: const Icon(Icons.comment_rounded),
      ),
      IconButton(
        iconSize: 28,
        visualDensity: VisualDensity.compact,
        onPressed:
            nextChapterId == null ? null : () => onNavigateTo(nextChapterId!),
        icon: const Icon(Icons.skip_next_rounded),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final theme = context.theme();
    final colorScheme = theme.colorScheme;

    // 收起时要完全滑出屏幕底部（Stack 在 SafeArea 内，需要额外加上系统安全区）。
    final screenBottomInset = MediaQuery.of(context).padding.bottom;
    return AnimatedPositioned(
      left: 0,
      right: 0,
      bottom: isVisible
          ? 0.0
          : -(_contentHeight + bottomPadding + screenBottomInset + 8),
      duration: motionDuration(context, _duration),
      curve: _curve,
      child: BarSwipeCollapse(
        up: false,
        onCollapse: onCollapse,
        child: Material(
        // 用不透明 Material 保证滑动过程中不出现任何透明度变化。
        type: MaterialType.canvas,
        color: backgroundColor ?? colorScheme.surface,
        elevation: 0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: Builder(
          builder: (context) {
            final fg = foregroundColor;
            final base = Theme.of(context);
            final barTheme = fg == null
                ? base
                : base.copyWith(
                    colorScheme: base.colorScheme.copyWith(
                      onSurface: fg,
                      onSurfaceVariant: fg,
                    ),
                    textTheme: base.textTheme.apply(
                      bodyColor: fg,
                      displayColor: fg,
                    ),
                    iconTheme: base.iconTheme.copyWith(color: fg),
                  );
            return Theme(
              data: barTheme,
              child: Padding(
        padding: EdgeInsets.only(
          bottom: bottomPadding,
          left: MediaQuery.paddingOf(context).left,
          right: MediaQuery.paddingOf(context).right,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showProgress)
              SizedBox(
                height: _progressRowHeight,
                child: _ProgressRow(
                  pageIndex: pageIndex,
                  pageCount: pageCount,
                  rightToLeft: rightToLeft,
                  onSeek: onSeek,
                ),
              ),
            SizedBox(
              height: _infoRowHeight,
              child: _ChapterRow(
                chapterTitle: chapterTitle,
                pageIndex: pageIndex,
                pageCount: pageCount,
                showPageNumbers: showProgress,
                onChapterListClicked: onChapterListClicked,
              ),
            ),
            SizedBox(
              height: bottomBarHeight,
              child: isDesktop
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: _buildActionButtons(),
                        ),
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: _buildActionButtons(),
                    ),
            ),
          ],
        ),
              ),
            );
          },
        ),
      ),
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  final int pageIndex;
  final int pageCount;
  final bool rightToLeft;
  final ValueChanged<int> onSeek;

  const _ProgressRow({
    required this.rightToLeft,
    required this.pageIndex,
    required this.pageCount,
    required this.onSeek,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = pageCount <= 1 ? 1 : pageCount;
    final ratio = total <= 1 ? 0.0 : pageIndex / (total - 1);

    return Row(
      textDirection: rightToLeft ? TextDirection.rtl : TextDirection.ltr,
      children: [
        const SizedBox(width: 16),
        Expanded(
          child: KeyboardControl(
            onAdjust: (forward) {
              // forward 表示按的是向右的方向键。
              final step = forward != rightToLeft ? 1 : -1;
              onSeek((pageIndex + step).clamp(0, total - 1));
              return true;
            },
            // 点击坐标会跟着镜像换算，进度条内部不用区分方向。
            child: Transform.flip(
              flipX: rightToLeft,
              child: ReaderProgressBar(
                ratio: ratio,
                dotCount: total.clamp(0, 48),
                onChanged: (value) => onSeek((value * (total - 1)).round()),
                onChangeEnd: (value) => onSeek((value * (total - 1)).round()),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '${pageIndex + 1}/$pageCount',
          style: theme.textTheme.labelSmall,
        ),
        const SizedBox(width: 12),
      ],
    );
  }
}

class _ChapterRow extends StatelessWidget {
  final String chapterTitle;
  final int pageIndex;
  final int pageCount;
  final bool showPageNumbers;
  final VoidCallback onChapterListClicked;

  const _ChapterRow({
    required this.chapterTitle,
    required this.pageIndex,
    required this.pageCount,
    required this.showPageNumbers,
    required this.onChapterListClicked,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;

    return Row(
      children: [
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            chapterTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        // 只有这个按钮会打开章节列表。
        IconButton(
          tooltip: '章节列表',
          visualDensity: VisualDensity.compact,
          iconSize: 22,
          onPressed: onChapterListClicked,
          icon: const Icon(Icons.list_rounded),
        ),
        Text(
          showPageNumbers ? '${pageIndex + 1}/$pageCount' : '',
          style: theme.textTheme.labelSmall,
        ),
        const SizedBox(width: 8),
        StreamBuilder<DateTime>(
          stream: Stream<DateTime>.periodic(
            const Duration(seconds: 30),
            (_) => DateTime.now(),
          ),
          initialData: DateTime.now(),
          builder: (context, snapshot) {
            final now = snapshot.data ?? DateTime.now();
            final text = '${now.hour.toString().padLeft(2, '0')}:'
                '${now.minute.toString().padLeft(2, '0')}';
            return Text(text, style: theme.textTheme.labelSmall);
          },
        ),
        const SizedBox(width: 12),
      ],
    );
  }
}
