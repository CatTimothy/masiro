import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show TreeSliverIndentationType;
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/misc/motion.dart';

/// 阅读页的章节目录：按卷分组，默认全部展开，点卷名收起或展开。
///
/// 点章节后用章节 id 关闭所在的弹层。
class ChapterListSheet extends StatefulWidget {
  const ChapterListSheet({
    super.key,
    required this.volumes,
    required this.currentChapterId,
  });

  final List<Volume> volumes;
  final int currentChapterId;

  @override
  State<ChapterListSheet> createState() => _ChapterListSheetState();
}

class _ChapterListSheetState extends State<ChapterListSheet> {
  static const double _rowHeight = 48;

  /// 卷和章节；收起状态由 [TreeSliver] 记在节点里。
  late final List<TreeSliverNode<Object>> _tree;
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    _tree = [
      for (final volume in widget.volumes)
        // 没有卷名就直接列出章节。
        if (volume.title.trim().isEmpty)
          for (final chapter in volume.chapters)
            TreeSliverNode<Object>(chapter)
        else
          TreeSliverNode<Object>(
            volume,
            expanded: true,
            children: [
              for (final chapter in volume.chapters)
                TreeSliverNode<Object>(chapter),
            ],
          ),
    ];
    final current = _tree
        .expand((node) => [node, ...node.children])
        .map((node) => node.content)
        .toList()
        .indexWhere(
          (row) => row is Chapter && row.id == widget.currentChapterId,
        );
    // 上面留一行，能看到前一章或所在的卷名。
    _controller = ScrollController(
      initialScrollOffset: current > 1 ? (current - 1) * _rowHeight : 0,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      controller: _controller,
      slivers: [
        TreeSliver<Object>(
          tree: _tree,
          indentation: TreeSliverIndentationType.none,
          toggleAnimationStyle: expansionAnimationStyle(context),
          treeRowExtentBuilder: (_, __) => _rowHeight,
          treeNodeBuilder: (context, node, style) => switch (node.content) {
            final Volume volume => _volumeRow(context, node, volume, style),
            final Object? chapter => _chapterRow(context, chapter! as Chapter),
          },
        ),
      ],
    );
  }

  Widget _volumeRow(
    BuildContext context,
    TreeSliverNode<Object?> node,
    Volume volume,
    AnimationStyle style,
  ) {
    return Semantics(
      expanded: node.isExpanded,
      child: ListTile(
        dense: true,
        title: Text(
          volume.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        trailing: AnimatedRotation(
          turns: node.isExpanded ? 0.5 : 0,
          duration: style.duration ?? TreeSliver.defaultAnimationDuration,
          child: const Icon(Icons.expand_more_rounded),
        ),
        onTap: () => TreeSliverController.of(context).toggleNode(node),
      ),
    );
  }

  Widget _chapterRow(BuildContext context, Chapter chapter) => ListTile(
        dense: true,
        contentPadding: const EdgeInsets.only(left: 32, right: 16),
        selected: chapter.id == widget.currentChapterId,
        title: Text(
          chapter.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => Navigator.of(context).pop(chapter.id),
      );
}
