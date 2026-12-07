import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';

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
  final ValueChanged<int> onSeek;
  final VoidCallback onChapterListClicked;

  const BottomBar({
    super.key,
    required this.isVisible,
    this.prevChapterId,
    this.nextChapterId,
    required this.onNavigateTo,
    required this.onSettingsClicked,
    required this.onCommentClicked,
    required this.chapterTitle,
    required this.pageIndex,
    required this.pageCount,
    required this.showProgress,
    required this.onSeek,
    required this.onChapterListClicked,
  });

  double get _contentHeight =>
      bottomBarHeight +
      _infoRowHeight +
      (showProgress ? _progressRowHeight : 0);

  @override
  Widget build(BuildContext context) {
    const horizontalPadding = 8.0;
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
      duration: _duration,
      curve: _curve,
      child: Material(
        // 用不透明 Material 保证滑动过程中不出现任何透明度变化。
        type: MaterialType.canvas,
        color: colorScheme.surface,
        elevation: 0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
        padding: EdgeInsets.only(bottom: bottomPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showProgress)
              SizedBox(
                height: _progressRowHeight,
                child: _ProgressRow(
                  pageIndex: pageIndex,
                  pageCount: pageCount,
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
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    iconSize: 28,
                    onPressed: prevChapterId == null
                        ? null
                        : () => onNavigateTo(prevChapterId!),
                    icon: const Icon(Icons.skip_previous_rounded),
                  ),
                  IconButton(
                    iconSize: 28,
                    onPressed: onSettingsClicked,
                    icon: const Icon(Icons.settings_rounded),
                  ),
                  IconButton(
                    iconSize: 28,
                    onPressed: onCommentClicked,
                    icon: const Icon(Icons.comment_rounded),
                  ),
                  IconButton(
                    iconSize: 28,
                    onPressed: nextChapterId == null
                        ? null
                        : () => onNavigateTo(nextChapterId!),
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  final int pageIndex;
  final int pageCount;
  final ValueChanged<int> onSeek;

  const _ProgressRow({
    required this.pageIndex,
    required this.pageCount,
    required this.onSeek,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final total = pageCount <= 1 ? 1 : pageCount;
    final maxValue = (total - 1).toDouble();
    final value = pageIndex.clamp(0, total - 1).toDouble();

    return Row(
      children: [
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _TicksPainter(
                    ticks: total.clamp(0, 60),
                    color: colorScheme.onSurface.withValues(alpha: 0.25),
                  ),
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2,
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                  ),
                ),
                child: Slider(
                  value: value,
                  min: 0,
                  max: maxValue <= 0 ? 1 : maxValue,
                  divisions: maxValue <= 0 ? null : total - 1,
                  label: '${pageIndex + 1} / $pageCount',
                  onChanged: (v) => onSeek(v.round()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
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

class _TicksPainter extends CustomPainter {
  final int ticks;
  final Color color;

  _TicksPainter({required this.ticks, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (ticks <= 1) {
      return;
    }
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final y = size.height / 2;
    for (var i = 0; i < ticks; i++) {
      final x = size.width * i / (ticks - 1);
      canvas.drawLine(Offset(x, y - 5), Offset(x, y + 5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TicksPainter oldDelegate) {
    return oldDelegate.ticks != ticks || oldDelegate.color != color;
  }
}
