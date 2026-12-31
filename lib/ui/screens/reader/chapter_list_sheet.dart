import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/volume.dart';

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

  /// 收起的卷（在 [ChapterListSheet.volumes] 里的下标）。
  final _collapsed = <int>{};
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    final current = _rows().indexWhere(
      (row) => row.chapter?.id == widget.currentChapterId,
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

  /// 展开后的所有行；`chapter` 为 null 的是卷名。
  List<({int volume, Chapter? chapter})> _rows() => [
        for (final (index, volume) in widget.volumes.indexed) ...[
          if (volume.title.trim().isNotEmpty) (volume: index, chapter: null),
          if (!_collapsed.contains(index))
            for (final chapter in volume.chapters)
              (volume: index, chapter: chapter),
        ],
      ];

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    return ListView.builder(
      controller: _controller,
      itemExtent: _rowHeight,
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];
        final chapter = row.chapter;
        return chapter == null
            ? _volumeRow(context, row.volume)
            : _chapterRow(context, chapter);
      },
    );
  }

  Widget _volumeRow(BuildContext context, int index) {
    final expanded = !_collapsed.contains(index);
    return Semantics(
      expanded: expanded,
      child: ListTile(
        dense: true,
        title: Text(
          widget.volumes[index].title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        trailing: Icon(
          expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
        ),
        onTap: () => setState(() {
          if (!_collapsed.remove(index)) {
            _collapsed.add(index);
          }
        }),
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
