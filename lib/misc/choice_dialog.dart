import 'package:flutter/material.dart';

/// 统一的单选弹窗：标题与选项的左边距、字号与「切换账号」弹窗一致
/// （AlertDialog + ListTile），避免不同设置项弹窗样式不一致。
Future<T?> showChoiceDialog<T>({
  required BuildContext context,
  required String title,
  required List<(T value, String label)> options,
  required T selected,
}) {
  return showDialog<T>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in options)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(label),
              trailing: value == selected ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(context).pop(value),
            ),
        ],
      ),
    ),
  );
}
