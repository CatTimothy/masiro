import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';

/// 分卷章节列表右上角的按钮：全部展开或收起、切换正序和倒序。
class VolumeListToolbar extends StatelessWidget {
  const VolumeListToolbar({
    super.key,
    required this.allExpanded,
    required this.onToggleAll,
    required this.reversed,
    required this.onToggleOrder,
  });

  final bool allExpanded;
  final VoidCallback onToggleAll;
  final bool reversed;
  final VoidCallback? onToggleOrder;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return SizedBox(
      height: 48,
      child: Align(
        alignment: Alignment.topRight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: allExpanded
                  ? localizations.chapterCollapseAll
                  : localizations.chapterExpandAll,
              onPressed: onToggleAll,
              icon: Icon(
                allExpanded
                    ? Icons.unfold_less_rounded
                    : Icons.unfold_more_rounded,
              ),
            ),
            IconButton(
              tooltip: reversed
                  ? localizations.chapterRestoreOrder
                  : localizations.chapterReverseOrder,
              onPressed: onToggleOrder,
              icon: const Icon(Icons.swap_vert_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
