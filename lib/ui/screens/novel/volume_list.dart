import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/manual_tooltip.dart';

class VolumeList extends StatefulWidget {
  final List<Volume> volumes;
  final int lastReadChapterId;
  final void Function(Chapter c, Volume v) onTap;
  final bool reversed;
  final VoidCallback? onToggleOrder;

  const VolumeList({
    super.key,
    required this.volumes,
    required this.lastReadChapterId,
    required this.onTap,
    this.reversed = false,
    this.onToggleOrder,
  });

  @override
  State<VolumeList> createState() => _VolumeListState();
}

class _VolumeListState extends State<VolumeList> {
  late List<_VolumePanel> panels;

  /// 展开过的卷才真正构造章节列表：详情页有 600+ 章时，原实现每次重建都会
  /// 一次构造所有卷的所有 ListTile。进入阅读页路由切换/刷新会触发详情页重建，
  /// 那一帧会被拖到几百毫秒。这里折叠的卷先给空 body，只有展开时才构造。
  /// 折叠后先保留 body 让收起动画有内容，数据变化时再清掉。
  final Map<int, Widget> _bodies = {};

  @override
  void initState() {
    super.initState();
    _buildPanels();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 主题/语言/屏幕尺寸变了，已缓存的章节文字样式和颜色会过期，清掉重算。
    _bodies.clear();
  }

  @override
  void didUpdateWidget(covariant VolumeList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lastReadChapterId != widget.lastReadChapterId ||
        !identical(oldWidget.volumes, widget.volumes)) {
      final expandedIds = <int>{
        for (final panel in panels)
          if (panel.isExpanded) panel.volume.id,
      };
      _bodies.clear();
      _buildPanels(extraExpanded: expandedIds);
    }
  }

  void _buildPanels({Set<int>? extraExpanded}) {
    panels = widget.volumes.map((v) {
      final index = v.chapters.indexWhere(
        (c) => c.id == widget.lastReadChapterId,
      );
      return _VolumePanel(
        volume: v,
        isExpanded:
            index != -1 || (extraExpanded?.contains(v.id) ?? false),
      );
    }).toList();
  }

  void _setExpanded(int index, bool expanded) {
    setState(() {
      panels[index].isExpanded = expanded;
      if (expanded) {
        // 重新展开时按当前 lastRead 重建高亮
        _bodies.remove(index);
      }
    });
  }

  bool get _allExpanded =>
      panels.isNotEmpty && panels.every((panel) => panel.isExpanded);

  void _expandAll() {
    if (panels.isEmpty) {
      return;
    }
    setState(() {
      for (final panel in panels) {
        panel.isExpanded = true;
      }
    });
  }

  void _collapseAll() {
    if (panels.isEmpty) {
      return;
    }
    setState(() {
      for (final panel in panels) {
        panel.isExpanded = false;
      }
    });
  }

  Widget _buildChapterBody(BuildContext context, _VolumePanel panel) {
    return Column(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final allExpanded = _allExpanded;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (panels.isNotEmpty)
          SizedBox(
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
                    onPressed: allExpanded ? _collapseAll : _expandAll,
                    icon: Icon(
                      allExpanded
                          ? Icons.unfold_less_rounded
                          : Icons.unfold_more_rounded,
                    ),
                  ),
                  IconButton(
                    tooltip: widget.reversed
                        ? localizations.chapterRestoreOrder
                        : localizations.chapterReverseOrder,
                    onPressed: widget.onToggleOrder,
                    icon: const Icon(Icons.swap_vert_rounded),
                  ),
                ],
              ),
            ),
          ),
        ExpansionPanelList(
          animationDuration: motionDuration(context, kThemeAnimationDuration),
          expansionCallback: (int index, bool isExpanded) {
            _setExpanded(index, isExpanded);
          },
          children: panels
              .asMap()
              .map((index, panel) {
                final expansionPanel =
                    buildExpansionPanel(context, index, panel);
                return MapEntry(index, expansionPanel);
              })
              .values
              .toList(),
        ),
      ],
    );
  }

  ExpansionPanel buildExpansionPanel(
    BuildContext context,
    int index,
    _VolumePanel panel,
  ) {
    final textTheme = context.textTheme();
    final keepBody = panel.isExpanded || _bodies.containsKey(index);
    final Widget body;
    if (keepBody) {
      body = _bodies.putIfAbsent(
        index,
        () => _buildChapterBody(context, panel),
      );
    } else {
      body = const SizedBox.shrink();
    }
    return ExpansionPanel(
      headerBuilder: (BuildContext context, bool isExpanded) {
        return ListTile(
          title: Text(
            ZhConversion.convert(panel.volume.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          onTap: () => _setExpanded(index, !panels[index].isExpanded),
        );
      },
      body: body,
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
