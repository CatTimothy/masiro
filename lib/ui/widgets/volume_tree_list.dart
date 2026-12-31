import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/ui/widgets/volume_list_toolbar.dart';

/// 按卷分组的章节列表：默认全部展开，可逐卷收起；只构建看得到的行。
class VolumeTreeList extends StatefulWidget {
  const VolumeTreeList({
    super.key,
    required this.volumes,
    required this.rowHeight,
    required this.volumeBuilder,
    required this.chapterBuilder,
    this.initialChapterId,
    this.hideUntitledVolumes = false,
    this.reversed = false,
    this.onToggleOrder,
  });

  final List<Volume> volumes;

  /// 卷名和章节每行的高度。
  final double rowHeight;

  /// 卷名行；`arrow` 是随展开状态转动的箭头，`toggle` 收起或展开这一卷。
  final Widget Function(
    BuildContext context,
    Volume volume,
    Widget arrow,
    VoidCallback toggle,
  ) volumeBuilder;

  final Widget Function(BuildContext context, Chapter chapter) chapterBuilder;

  /// 打开时滚到这一章。
  final int? initialChapterId;

  /// 没有卷名的卷不显示卷名行，直接列出章节。
  final bool hideUntitledVolumes;

  /// [volumes] 是否已经倒过来；切换后重新滚到 [initialChapterId]。
  final bool reversed;

  /// 给了才在列表上方显示「全部展开/收起」和排序按钮。
  final VoidCallback? onToggleOrder;

  @override
  State<VolumeTreeList> createState() => _VolumeTreeListState();
}

/// 目录里的一行：`chapters` 为 null 的是卷名，否则是一章，
/// 或正在收起、展开的一段章节。
typedef _Row = ({Volume volume, List<Chapter>? chapters, bool animating});

/// 不用 `TreeSliver`：Flutter 3.29 里它绘制时不算滚动量，滚动后整个目录是空白的。
class _VolumeTreeListState extends State<VolumeTreeList>
    with SingleTickerProviderStateMixin {
  /// 收起的卷的 id，切换顺序后仍然对得上。
  final _collapsed = <int>{};

  /// 正在收起或展开的卷；[_expansion] 是它露出的比例。
  int? _animatingVolume;
  late final AnimationController _expansion;
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    _expansion = AnimationController(vsync: this)
      ..addListener(() => setState(() {}));
    _controller = ScrollController(initialScrollOffset: _initialOffset());
  }

  @override
  void didUpdateWidget(covariant VolumeTreeList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reversed != widget.reversed) {
      _stopAnimation();
      _revealInitialChapter();
    }
  }

  /// [VolumeTreeList.initialChapterId] 的滚动位置；
  /// 上面留一行，能看到前一章或所在的卷名。
  double _initialOffset() {
    final current = _rows().indexWhere(
      (row) => row.chapters?.firstOrNull?.id == widget.initialChapterId,
    );
    return current > 1 ? (current - 1) * widget.rowHeight : 0;
  }

  void _revealInitialChapter() {
    // 等新的行排好，才知道最多能滚到哪里。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final max = _controller.position.maxScrollExtent;
        _controller.jumpTo(math.min(_initialOffset(), max));
      }
    });
  }

  void _stopAnimation() {
    _animatingVolume = null;
    _expansion.stop();
  }

  bool _hasHeader(Volume volume) =>
      !widget.hideUntitledVolumes || volume.title.trim().isNotEmpty;

  void _toggleAll({required bool expand}) {
    setState(() {
      _stopAnimation();
      _collapsed.clear();
      if (!expand) {
        // 没有卷名行的卷收起后就点不开了，保持展开。
        _collapsed.addAll(
          widget.volumes.where(_hasHeader).map((volume) => volume.id),
        );
      }
    });
    _revealInitialChapter();
  }

  @override
  void dispose() {
    _expansion.dispose();
    _controller.dispose();
    super.dispose();
  }

  List<_Row> _rows() => [
        for (final volume in widget.volumes) ...[
          if (_hasHeader(volume))
            (volume: volume, chapters: null, animating: false),
          if (volume.id == _animatingVolume)
            (
              volume: volume,
              // 动画只需要盖住一屏，几百章的卷不用全部构建。
              chapters: volume.chapters.take(_rowsPerScreen).toList(),
              animating: true,
            )
          else if (!_collapsed.contains(volume.id))
            for (final chapter in volume.chapters)
              (volume: volume, chapters: [chapter], animating: false),
        ],
      ];

  int get _rowsPerScreen =>
      (_controller.position.viewportDimension / widget.rowHeight).ceil();

  double _extentOf(_Row row) => row.animating
      ? row.chapters!.length * widget.rowHeight * _expansion.value
      : widget.rowHeight;

  Future<void> _toggle(int volume) async {
    final expand = _collapsed.contains(volume);
    final duration = motionDuration(context, kThemeAnimationDuration);
    setState(() {
      expand ? _collapsed.remove(volume) : _collapsed.add(volume);
      _animatingVolume = null;
    });
    if (duration == Duration.zero) {
      _expansion.stop();
      return;
    }
    _expansion.value = expand ? 0 : 1;
    setState(() => _animatingVolume = volume);
    try {
      await _expansion
          .animateTo(
            expand ? 1 : 0,
            duration: duration,
            curve: Curves.easeInOut,
          )
          .orCancel;
    } on TickerCanceled {
      // 又点了别的卷，或弹层已关闭：由后一次操作接手。
      return;
    }
    setState(() => _animatingVolume = null);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    final list = ListView.builder(
      controller: _controller,
      padding: EdgeInsets.zero,
      itemCount: rows.length,
      itemExtentBuilder: (index, _) =>
          index < rows.length ? _extentOf(rows[index]) : null,
      itemBuilder: (context, index) {
        final row = rows[index];
        final chapters = row.chapters;
        if (chapters == null) {
          return _volumeRow(context, row.volume);
        }
        return row.animating
            ? _animatingRows(context, chapters)
            : widget.chapterBuilder(context, chapters.single);
      },
    );
    if (widget.onToggleOrder == null || widget.volumes.isEmpty) {
      return list;
    }
    final allExpanded = _collapsed.isEmpty;
    return Column(
      children: [
        VolumeListToolbar(
          allExpanded: allExpanded,
          onToggleAll: () => _toggleAll(expand: !allExpanded),
          reversed: widget.reversed,
          onToggleOrder: widget.onToggleOrder,
        ),
        Expanded(child: list),
      ],
    );
  }

  /// 从卷名下面滑出或收回的一段章节。
  Widget _animatingRows(BuildContext context, List<Chapter> chapters) {
    final height = chapters.length * widget.rowHeight;
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.bottomCenter,
        minHeight: height,
        maxHeight: height,
        // 自带一层 Material，点按和选中的底色才会跟着裁切。
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              for (final chapter in chapters)
                SizedBox(
                  height: widget.rowHeight,
                  child: widget.chapterBuilder(context, chapter),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _volumeRow(BuildContext context, Volume volume) {
    final expanded = !_collapsed.contains(volume.id);
    return Semantics(
      // 前面的卷收起后行号会变，避免箭头状态串到别的卷上。
      key: ValueKey(volume.id),
      expanded: expanded,
      child: widget.volumeBuilder(
        context,
        volume,
        AnimatedRotation(
          turns: expanded ? 0.5 : 0,
          duration: motionDuration(context, kThemeAnimationDuration),
          child: const Icon(Icons.expand_more_rounded),
        ),
        () => _toggle(volume.id),
      ),
    );
  }
}
