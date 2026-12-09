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
  static const double _defaultCenterRatio = 0.74;

  /// 默认离右边的距离。
  static const double _edgeMargin = 20;

  /// 相对屏幕的归一化位置（按钮左上角）；null 表示没拖过。
  double? _x;
  double? _y;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    // 位置带版本号：旧版本写的过时默认位置会被忽略。
    final saved = PreferencesRepository().chapterActionsPosition;
    if (saved != null) {
      _x = saved.x;
      _y = saved.y;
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
        final spanX = (width - _buttonSize).clamp(1.0, double.infinity);
        final spanY = (height - _buttonSize).clamp(1.0, double.infinity);
        final left = _x == null
            ? (width - _buttonSize - _edgeMargin)
                .clamp(0.0, width - _buttonSize)
            : (_x! * spanX).clamp(0.0, width - _buttonSize);
        final buttonTop = _y == null
            ? (height * _defaultCenterRatio - _buttonSize / 2)
                .clamp(0.0, height - _buttonSize)
            : (_y! * spanY).clamp(0.0, height - _buttonSize);

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: left,
              // 上方固定预留展开区：展开时按钮不动，只有三个功能出现。
              top: buttonTop - _itemsHeight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (details) {
                  setState(() {
                    _x = ((left + details.delta.dx) / spanX).clamp(0.0, 1.0);
                    _y = ((buttonTop + details.delta.dy) / spanY)
                        .clamp(0.0, 1.0);
                  });
                },
                onPanEnd: (_) {
                  final x = _x;
                  final y = _y;
                  if (x != null && y != null) {
                    PreferencesRepository().setChapterActionsPosition(x, y);
                  }
                },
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
                    _mainButton(theme),
                  ],
                ),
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
