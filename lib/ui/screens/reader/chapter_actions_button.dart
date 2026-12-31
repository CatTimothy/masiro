import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';

/// 阅读页的悬浮操作按钮：呼出顶栏/底栏时出现，位置固定在底栏上方，不可拖动。
/// 点开后向上（或向左）展开 点赞 / 分享 / 打赏（文内搜索移到了顶栏）。
class ChapterActionsButton extends StatefulWidget {
  const ChapterActionsButton({
    super.key,
    required this.likeCount,
    this.liked = false,
    required this.onLike,
    required this.onShare,
    this.onReward,
    required this.visible,
    required this.barColor,
    required this.foregroundColor,
    required this.itemColor,
    required this.itemForegroundColor,
    required this.bottomOffset,
    this.expandAxis = Axis.vertical,
  });

  static const double buttonSize = 48;


  /// 点赞数（null 时不显示数字）。
  final int? likeCount;

  /// 是否已点赞：实心图标表示已点赞，空心表示未点赞。
  final bool liked;

  final VoidCallback onLike;
  final VoidCallback onShare;

  /// 打赏，null 时不显示。
  final VoidCallback? onReward;

  /// 只在呼出底栏（HUD）时显示。
  final bool visible;

  /// 主按钮底色（与顶栏/底栏一致）。
  final Color barColor;

  /// 主按钮图标颜色。
  final Color foregroundColor;

  /// 展开后三个按钮的底色。
  final Color itemColor;

  /// 展开后三个按钮的图标颜色。
  final Color itemForegroundColor;

  /// 距屏幕底部的高度（底部进度的条/底栏高度 + 间距）。
  final double bottomOffset;

  /// 展开方向：竖直向上，或水平向左。
  final Axis expandAxis;

  @override
  State<ChapterActionsButton> createState() => _ChapterActionsButtonState();
}

class _ChapterActionsButtonState extends State<ChapterActionsButton> {
  static const double _buttonSize = ChapterActionsButton.buttonSize;
  static const double _gap = 12;

  bool _expanded = false;

  @override
  void didUpdateWidget(covariant ChapterActionsButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.visible && _expanded) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.localizations();
    final rightInset = MediaQuery.paddingOf(context).right;
    const width = _buttonSize;
    final vertical = widget.expandAxis == Axis.vertical;
    final children = <Widget>[
      for (final item in [
        (
          widget.liked ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined,
          widget.likeCount?.toString(),
          widget.liked,
          widget.onLike,
        ),
        (Icons.share_rounded, l.share, false, widget.onShare),
        if (widget.onReward case final onReward?)
          (Icons.favorite_rounded, l.readerReward, false, onReward),
      ])
        Padding(
          padding: vertical
              ? const EdgeInsets.only(bottom: _gap)
              : const EdgeInsets.only(right: _gap),
          child: _ItemButton(
            icon: item.$1,
            label: item.$2,
            background: widget.itemColor,
            foreground: item.$3
                ? Theme.of(context).colorScheme.primary
                : widget.itemForegroundColor,
            onTap: () {
              setState(() => _expanded = false);
              item.$4();
            },
          ),
        ),
    ];

    return Positioned(
      right: rightInset + 16,
      bottom: widget.bottomOffset,
      child: IgnorePointer(
        ignoring: !widget.visible,
        child: AnimatedOpacity(
          opacity: widget.visible ? 1 : 0,
          duration: motionDuration(context, const Duration(milliseconds: 200)),
          child: Flex(
            direction: widget.expandAxis,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AnimatedSize(
                duration: motionDuration(
                  context,
                  const Duration(milliseconds: 180),
                ),
                curve: Curves.easeOutCubic,
                child: _expanded
                    ? Flex(
                        direction: widget.expandAxis,
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: children,
                      )
                    : vertical
                        ? const SizedBox(width: _buttonSize)
                        : const SizedBox(height: _buttonSize),
              ),
              SizedBox(
                width: width,
                height: _buttonSize,
                child: Material(
                  color: widget.barColor,
                  shape: const CircleBorder(),
                  elevation: 3,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: AnimatedRotation(
                      turns: _expanded ? 0.125 : 0,
                      duration: motionDuration(
                        context,
                        const Duration(milliseconds: 180),
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        color: widget.foregroundColor,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemButton extends StatelessWidget {
  final IconData icon;
  final String? label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  const _ItemButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      shape: const CircleBorder(),
      elevation: 2,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: foreground),
              if (label != null)
                Text(
                  label!,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(fontSize: 9, color: foreground),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
