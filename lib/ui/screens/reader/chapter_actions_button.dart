import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';

/// 阅读页的悬浮操作按钮：可拖动、位置记忆，点开后以按钮为中心向上展开
/// 点赞 / 分享 / 打赏。
class ChapterActionsButton extends StatefulWidget {
  const ChapterActionsButton({
    super.key,
    required this.likeCount,
    required this.onSearch,
    required this.onLike,
    required this.onShare,
    required this.onReward,
  });

  /// 点赞数（null 时不显示数字）。
  final int? likeCount;

  final VoidCallback onSearch;
  final VoidCallback onLike;
  final VoidCallback onShare;
  final VoidCallback onReward;

  @override
  State<ChapterActionsButton> createState() => _ChapterActionsButtonState();
}

class _ChapterActionsButtonState extends State<ChapterActionsButton> {
  static const double _buttonSize = 48;
  static const double _gap = 12;

  /// 展开的三个功能与主按钮之间留出的空隙。
  static const double _buttonGap = 22;

  /// 默认高度：按钮中心在屏幕高度的这个比例处。
  static const double _defaultCenterRatio = 0.8;

  /// 默认离右边的距离。
  static const double _edgeMargin = 20;

  /// 距右边 / 下边的像素；null 表示没拖过（用默认位置）。
  double? _right;
  double? _bottom;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    // 位置带版本号：旧版本写的过时默认位置会被忽略。
    final saved = PreferencesRepository().chapterActionsPosition;
    if (saved != null) {
      _right = saved.right;
      _bottom = saved.bottom;
    }
  }

  static const int _itemCount = 4;

  double get _itemsHeight =>
      _itemCount * _buttonSize + (_itemCount - 1) * _gap + _buttonGap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        // 位置按「距右下角的像素」保存：旋转屏幕时相对角落不变。
        final right = _right ?? _edgeMargin;
        final bottom = _bottom ??
            (height * (1 - _defaultCenterRatio) - _buttonSize / 2)
                .clamp(_edgeMargin, height);
        final maxLeft = (width - _buttonSize).clamp(0.0, double.infinity);
        final maxTop = (height - _buttonSize).clamp(0.0, double.infinity);
        final left = (width - _buttonSize - right).clamp(0.0, maxLeft);
        final buttonTop = (height - _buttonSize - bottom).clamp(0.0, maxTop);

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: left,
              // 上方固定预留展开区：展开时按钮不动，只有三个功能出现。
              top: buttonTop - _itemsHeight,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SizedBox(
                      height: _itemsHeight,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: _buttonGap),
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: AnimatedOpacity(
                            opacity: _expanded ? 1 : 0,
                            duration: const Duration(milliseconds: 160),
                            child: IgnorePointer(
                              ignoring: !_expanded,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  _action(
                                    theme: theme,
                                    icon: Icons.search_rounded,
                                    label: '文内搜索',
                                    onTap: _onAction(widget.onSearch),
                                  ),
                                  const SizedBox(height: _gap),
                                  _action(
                                    theme: theme,
                                    icon: Icons.thumb_up_alt_rounded,
                                    label: widget.likeCount?.toString(),
                                    onTap: _onAction(widget.onLike),
                                  ),
                                  const SizedBox(height: _gap),
                                  _action(
                                    theme: theme,
                                    icon: Icons.share_rounded,
                                    label: '分享',
                                    onTap: _onAction(widget.onShare),
                                  ),
                                  const SizedBox(height: _gap),
                                  _action(
                                    theme: theme,
                                    icon: Icons.favorite_rounded,
                                    label: '打赏',
                                    onTap: _onAction(widget.onReward),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 只有主按钮能拖动：收起时上方那块空白不能拦截手势，
                    // 否则在按钮上方滑动会把按钮一起拖走。
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: (details) {
                        setState(() {
                          final newLeft =
                              (left + details.delta.dx).clamp(0.0, maxLeft);
                          final newTop =
                              (buttonTop + details.delta.dy).clamp(0.0, maxTop);
                          _right = width - _buttonSize - newLeft;
                          _bottom = height - _buttonSize - newTop;
                        });
                      },
                      onPanEnd: (_) {
                        final right = _right;
                        final bottom = _bottom;
                        if (right != null && bottom != null) {
                          PreferencesRepository().setChapterActionsPosition(
                            right: right,
                            bottom: bottom,
                          );
                        }
                      },
                      child: _mainButton(theme),
                    ),
                  ],
                ),
            ),
          ],
        );
      },
    );
  }

  VoidCallback _onAction(VoidCallback action) {
    return () {
      setState(() => _expanded = false);
      action();
    };
  }

  Widget _mainButton(ThemeData theme) {
    return Material(
      color: theme.colorScheme.primaryContainer,
      shape: const CircleBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => setState(() => _expanded = !_expanded),
        child: SizedBox(
          width: _buttonSize,
          height: _buttonSize,
          child: AnimatedRotation(
            turns: _expanded ? 0.125 : 0,
            duration: const Duration(milliseconds: 180),
            child: Icon(
              Icons.add_rounded,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
        ),
      ),
    );
  }

  Widget _action({
    required ThemeData theme,
    required IconData icon,
    required String? label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      shape: const CircleBorder(),
      elevation: 2,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: _buttonSize,
          height: _buttonSize,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
              if (label != null)
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 9,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
