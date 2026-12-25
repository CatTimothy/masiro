import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';

/// 搜索框里的关键词 + 已选筛选项。
///
/// 按顺序放入放得下的筛选项，其余收成「+N」；关键词至少保留一半宽度
/// （关键词更短时按实际宽度）。
class SearchBarFilters extends StatelessWidget {
  const SearchBarFilters({
    super.key,
    required this.text,
    required this.labels,
    this.textStyle,
  });

  final String text;
  final TextStyle? textStyle;
  final List<String> labels;

  static const double _gap = 6;
  static const double _padding = 8;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: textStyle,
    );
    if (labels.isEmpty) {
      return label;
    }
    final colorScheme = context.colorScheme();
    final chipStyle = (context.textTheme().labelMedium ?? const TextStyle())
        .copyWith(color: colorScheme.onSecondaryContainer);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        double chipWidth(String value) =>
            _measure(context, value, chipStyle) + _padding * 2 + _gap;

        final textWidth = math.min(
          _measure(context, text, textStyle),
          maxWidth / 2,
        );
        final available = maxWidth - textWidth;
        final widths = [for (final value in labels) chipWidth(value)];
        var count = labels.length;
        var used = widths.fold<double>(0, (sum, width) => sum + width);
        while (count > 0 &&
            used + (count < labels.length ? chipWidth(_more(count)) : 0) >
                available) {
          count--;
          used -= widths[count];
        }
        final shown = [
          ...labels.take(count),
          // 一个都放不下时不显示，右侧筛选图标仍会提示有筛选。
          if (count > 0 && count < labels.length) _more(count),
        ];
        return Row(
          children: [
            // 关键词占满剩余宽度，筛选项靠右贴着筛选图标。
            Expanded(child: label),
            for (final value in shown)
              Container(
                margin: const EdgeInsets.only(left: _gap),
                padding: const EdgeInsets.symmetric(
                  horizontal: _padding,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(value, maxLines: 1, style: chipStyle),
              ),
          ],
        );
      },
    );
  }

  String _more(int count) => '+${labels.length - count}';

  double _measure(BuildContext context, String value, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return width;
  }
}
