import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';

/// 阅读页的悬浮操作按钮：可拖动、位置记忆，点开后以按钮为中心向上展开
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

  /// 旧版本写入的默认位置，命中时按「没拖过」处理，换成新的右下角默认。
  static const double _legacyX = 0.84;
  static const double _legacyY = 0.68;

  /// 相对屏幕的归一化位置（按钮左上角）；null 表示没拖过，用右下角默认。
  double? _x;
  double? _y;
  bool _expanded = false;

  /// 默认离右边、下边的距离。
  static const double _edgeMargin = 20;

  @override
  void initState() {
    super.initState();
    final prefs = PreferencesRepository();
    final x = prefs.chapterActionsX;
    final y = prefs.chapterActionsY;
    final legacy = x != null &&
        y != null &&
        (x - _legacyX).abs() < 0.02 &&
        (y - _legacyY).abs() < 0.02;
    if (x != null && y != null && !legacy) {
      _x = x;
      _y = y;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = widget.likeCount;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        const items = 3;
        final expandedHeight = items * (_buttonSize + _gap);
        final spanX = (width - _buttonSize).clamp(1.0, double.infinity);
        final spanY = (height - _buttonSize).clamp(1.0, double.infinity);

        // 按钮收起时的位置（默认贴右下角，留出边距）
        final buttonLeft = _x == null
            ? (width - _buttonSize - _edgeMargin)
                .clamp(0.0, width - _buttonSize)
            : (_x! * spanX).clamp(0.0, width - _buttonSize);
        final buttonTop = _y == null
            ? (height - _buttonSize - _edgeMargin)
                .clamp(0.0, height - _buttonSize)
            : (_y! * spanY).clamp(0.0, height - _buttonSize);

        return Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              left: buttonLeft,
              // 以按钮为基准向上长：整体高度变大时，把 top 往上挪，
              // 按钮本身位置不变，展开的三个功能出现在按钮上方。
              top: buttonTop - (_expanded ? expandedHeight : 0),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (details) {
                  setState(() {
                    _x = ((buttonLeft + details.delta.dx) / spanX)
                        .clamp(0.0, 1.0);
                    _y = ((buttonTop + details.delta.dy) / spanY)
                        .clamp(0.0, 1.0);
                  });
                },
                onPanEnd: (_) {
                  final x = _x;
                  final y = _y;
                  if (x != null && y != null) {
                    PreferencesRepository()
                        .setChapterActionsPosition(x, y);
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (_expanded) ...[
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
