import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';

/// 阅读页的悬浮操作按钮：可拖动、位置记忆，点开后竖排展开
/// 点赞 / 分享 / 打赏。
class ChapterActionsButton extends StatefulWidget {
  const ChapterActionsButton({
    super.key,
    required this.likeCount,
    required this.onLike,
    required this.onShare,
    required this.onReward,
  });

  /// 点赞数（null 时不显示数字）。
  final int? likeCount;

  final VoidCallback onLike;
  final VoidCallback onShare;
  final VoidCallback onReward;

  @override
  State<ChapterActionsButton> createState() => _ChapterActionsButtonState();
}

class _ChapterActionsButtonState extends State<ChapterActionsButton> {
  static const double _buttonSize = 48;
  static const double _gap = 10;

  /// 相对屏幕的归一化位置（左上角）；null 表示还没拖过，用右下角默认位置。
  double? _x;
  double? _y;
  bool _expanded = false;

  /// 默认离右边、下边的距离。
  static const double _edgeMargin = 20;

  @override
  void initState() {
    super.initState();
    final prefs = PreferencesRepository();
    _x = prefs.chapterActionsX;
    _y = prefs.chapterActionsY;
  }

  void _savePosition(double x, double y) {
    _x = x;
    _y = y;
    PreferencesRepository().setChapterActionsPosition(x, y);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = widget.likeCount;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final spanX = (width - _buttonSize).clamp(1.0, double.infinity);
        final spanY = (height - _buttonSize).clamp(1.0, double.infinity);
        // 默认贴右下角，并留出边距；拖动过就按记忆的相对位置。
        final left = _x == null
            ? (width - _buttonSize - _edgeMargin).clamp(0.0, width - _buttonSize)
            : (_x! * spanX).clamp(0.0, width - _buttonSize);
        final top = _y == null
            ? (height - _buttonSize - _edgeMargin)
                .clamp(0.0, height - _buttonSize)
            : (_y! * spanY).clamp(0.0, height - _buttonSize);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: left,
              top: top,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (details) {
                  setState(() {
                    _x = ((left + details.delta.dx) / spanX).clamp(0.0, 1.0);
                    _y = ((top + details.delta.dy) / spanY).clamp(0.0, 1.0);
                  });
                },
                onPanEnd: (_) {
                  final x = _x;
                  final y = _y;
                  if (x != null && y != null) {
                    _savePosition(x, y);
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      child: _expanded
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _action(
                                  theme: theme,
                                  icon: Icons.thumb_up_alt_rounded,
                                  label: count == null ? null : '$count',
                                  onTap: () {
                                    setState(() => _expanded = false);
                                    widget.onLike();
                                  },
                                ),
                                const SizedBox(height: _gap),
                                _action(
                                  theme: theme,
                                  icon: Icons.share_rounded,
                                  label: '分享',
                                  onTap: () {
                                    setState(() => _expanded = false);
                                    widget.onShare();
                                  },
                                ),
                                const SizedBox(height: _gap),
                                _action(
                                  theme: theme,
                                  icon: Icons.favorite_rounded,
                                  label: '打赏',
                                  onTap: () {
                                    setState(() => _expanded = false);
                                    widget.onReward();
                                  },
                                ),
                                const SizedBox(height: _gap),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    Material(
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
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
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
