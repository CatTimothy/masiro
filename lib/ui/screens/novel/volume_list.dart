import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/manual_tooltip.dart';

class VolumeList extends StatefulWidget {
  final List<Volume> volumes;
  final int lastReadChapterId;
  final void Function(Chapter c, Volume v) onTap;

  const VolumeList({
    super.key,
    required this.volumes,
    required this.lastReadChapterId,
    required this.onTap,
  });

  @override
  State<VolumeList> createState() => _VolumeListState();
}

class _VolumeListState extends State<VolumeList> {
  late final List<_VolumePanel> panels;

  @override
  void initState() {
    super.initState();
    panels = widget.volumes.map((v) {
      final lastReadChapterId = widget.lastReadChapterId;
      final index = v.chapters.indexWhere((c) => c.id == lastReadChapterId);
      return _VolumePanel(volume: v, isExpanded: index != -1);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return ExpansionPanelList(
      expansionCallback: (int index, bool isExpanded) {
        setState(() {
          panels[index].isExpanded = isExpanded;
        });
      },
      children: panels
          .asMap()
          .map((index, panel) {
            final expansionPanel = buildExpansionPanel(context, index, panel);
            return MapEntry(index, expansionPanel);
          })
          .values
          .toList(),
    );
  }

  ExpansionPanel buildExpansionPanel(
    BuildContext context,
    int index,
    _VolumePanel panel,
  ) {
    final textTheme = context.textTheme();
    return ExpansionPanel(
      headerBuilder: (BuildContext context, bool isExpanded) {
        return ListTile(
          title: Text(
            ZhConversion.convert(panel.volume.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          onTap: () => setState(() {
            panels[index].isExpanded = !panels[index].isExpanded;
          }),
        );
      },
      body: Column(
        children: panel.volume.chapters.map((c) {
          final status = buildListTileTrailing(context, c.limitLv, c.cost);
          return ListTile(
            title: Text(
              ZhConversion.convert(c.title),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            // 右侧：更新日期（和网页端一致），标题过长会省略
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (status != null) ...[
                  status,
                  const SizedBox(width: 8),
                ],
                Text(
                  _formatChapterDate(c.updatedTime),
                  style: context.textTheme().bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant
                            .withValues(alpha: 0.8),
                      ),
                ),
              ],
            ),
            selected: c.id == widget.lastReadChapterId,
            onTap: () => widget.onTap(c, panel.volume),
          );
        }).toList(),
      ),
      isExpanded: panel.isExpanded,
    );
  }

  Widget? buildListTileTrailing(BuildContext context, int limitLv, int cost) {
    final localizations = context.localizations();
    if (limitLv == 0 && cost > 0) {
      return Text('${cost}G');
    }
    const icon = Icon(Icons.info_outline_rounded);
    if (limitLv > 0 && cost == 0) {
      return ManualTooltip(
        icon: icon,
        tooltip: localizations.levelLimitMessage(limitLv),
      );
    }
    if (limitLv > 0 && cost > 0) {
      return ManualTooltip(
        icon: icon,
        tooltip: localizations.levelLimitAndCostMessage(cost, limitLv),
      );
    }
    return null;
  }
}

class _VolumePanel {
  Volume volume;
  bool isExpanded;

  _VolumePanel({
    required this.volume,
    this.isExpanded = false,
  });
}

/// 章节列表右侧的日期，格式 `yy-MM-dd`（与站点一致）。
String _formatChapterDate(DateTime time) {
  final local = time.toLocal();
  final year = (local.year % 100).toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}
