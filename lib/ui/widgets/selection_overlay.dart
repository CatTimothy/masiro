import 'package:flutter/material.dart';

/// 多选时叠在列表项上的状态：选中的盖主题色遮罩，并显示勾选圈。
///
/// 只负责显示，点击仍由 [child] 处理。
class SelectableItemOverlay extends StatelessWidget {
  const SelectableItemOverlay({
    super.key,
    required this.selecting,
    required this.selected,
    required this.child,
    this.margin = EdgeInsets.zero,
    this.radius = 12,
    this.badgeAlignment = Alignment.topRight,
  });

  /// 是否处于多选状态；否则只显示 [child]。
  final bool selecting;
  final bool selected;

  /// [child] 自带的外边距，遮罩不盖住这部分。
  final EdgeInsets margin;
  final double radius;

  /// 勾选圈的位置。
  final Alignment badgeAlignment;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!selecting) {
      return child;
    }
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          if (selected)
            // 主题色遮罩加描边；墨水屏上颜色不明显，靠描边区分。
            Positioned.fill(
              key: const ValueKey('selected-mask'),
              child: IgnorePointer(
                child: Padding(
                  padding: margin,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.24),
                      border: Border.all(color: scheme.primary, width: 2),
                      borderRadius: BorderRadius.circular(radius),
                    ),
                  ),
                ),
              ),
            ),
          IgnorePointer(
            child: Container(
              alignment: badgeAlignment,
              padding: const EdgeInsets.all(6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
