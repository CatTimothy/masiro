import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/misc/chapter.dart';
import 'package:masiro/ui/widgets/volume_tree_list.dart';

/// 阅读页的章节目录：按卷分组，默认全部展开，点卷名收起或展开。
///
/// 点章节后用章节 id 关闭所在的弹层。
class ChapterListSheet extends StatefulWidget {
  const ChapterListSheet({
    super.key,
    required this.volumes,
    required this.currentChapterId,
    this.initialReversed = false,
    this.onOrderChanged,
  });

  final List<Volume> volumes;
  final int currentChapterId;

  /// 打开时是否倒序；切换后通过 [onOrderChanged] 告知，由外面记住。
  final bool initialReversed;
  final ValueChanged<bool>? onOrderChanged;

  @override
  State<ChapterListSheet> createState() => _ChapterListSheetState();
}

class _ChapterListSheetState extends State<ChapterListSheet> {
  late bool _reversed = widget.initialReversed;

  void _toggleOrder() {
    setState(() => _reversed = !_reversed);
    widget.onOrderChanged?.call(_reversed);
  }

  @override
  Widget build(BuildContext context) {
    return VolumeTreeList(
      volumes: orderedVolumes(widget.volumes, reversed: _reversed),
      reversed: _reversed,
      onToggleOrder: _toggleOrder,
      rowHeight: 48,
      initialChapterId: widget.currentChapterId,
      hideUntitledVolumes: true,
      volumeBuilder: (context, volume, arrow, toggle) => ListTile(
        dense: true,
        title: Text(
          volume.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        trailing: arrow,
        onTap: toggle,
      ),
      chapterBuilder: (context, chapter) => ListTile(
        dense: true,
        contentPadding: const EdgeInsets.only(left: 32, right: 16),
        selected: chapter.id == widget.currentChapterId,
        title: Text(
          chapter.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => Navigator.of(context).pop(chapter.id),
      ),
    );
  }
}
