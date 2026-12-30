import 'package:flutter/material.dart';

/// 单选方块组：阅读设置里的方向、背景、翻页动画、字体等统一用它。
class ChoiceChipGroup<T> extends StatelessWidget {
  const ChoiceChipGroup({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.isEnabled,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;

  /// 只在选中其它项时回调；为 null 时整组禁用。
  final ValueChanged<T>? onChanged;

  /// 单独禁用某一项；为 null 时全部可选。
  final bool Function(T value)? isEnabled;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final value in values)
          ChoiceChip(
            label: Text(labelOf(value)),
            selected: value == selected,
            onSelected: onChanged == null || !(isEnabled?.call(value) ?? true)
                ? null
                : (isSelected) {
                    if (isSelected) {
                      onChanged(value);
                    }
                  },
          ),
      ],
    );
  }
}
