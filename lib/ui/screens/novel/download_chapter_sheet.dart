import 'dart:async';

import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/offline_download.dart';

/// 详情页下载弹窗的选择结果。
class DownloadChapterSelection {
  final Set<int> chapterIds;
  final bool includeImages;

  const DownloadChapterSelection({
    required this.chapterIds,
    required this.includeImages,
  });
}

/// 章节选择弹窗：全选/单选 + 文字+图/仅文字。
class DownloadChapterSheet extends StatefulWidget {
  final int novelId;
  final NovelDetail novel;

  const DownloadChapterSheet({
    super.key,
    required this.novelId,
    required this.novel,
  });

  @override
  State<DownloadChapterSheet> createState() => _DownloadChapterSheetState();
}

class _DownloadChapterSheetState extends State<DownloadChapterSheet> {
  /// 收起的卷（在 `widget.novel.volumes` 里的下标）。
  final _collapsed = <int>{};
  final _manager = OfflineDownloadManager.instance;
  final Set<int> _selected = <int>{};
  bool _includeImages = true;

  @override
  void initState() {
    super.initState();
    // 下载进行中时，刚下完的章节也会即时标出来。
    _manager.addListener(_onDownloadsChanged);
    unawaited(_loadDownloads());
  }

  @override
  void dispose() {
    _manager.removeListener(_onDownloadsChanged);
    super.dispose();
  }

  Future<void> _loadDownloads() async {
    await _manager.ensureLoaded();
    _onDownloadsChanged();
  }

  void _onDownloadsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  List<Volume> get _volumes => widget.novel.volumes;

  Iterable<Chapter> get _allChapters =>
      _volumes.expand((volume) => volume.chapters);

  /// 展开后的所有行；`chapter` 为 null 的是卷名。
  List<({int volume, Chapter? chapter})> _rows() => [
        for (final (index, volume) in _volumes.indexed) ...[
          (volume: index, chapter: null),
          if (!_collapsed.contains(index))
            for (final chapter in volume.chapters)
              (volume: index, chapter: chapter),
        ],
      ];

  bool get _allSelected {
    final all = _allChapters;
    return all.isNotEmpty && all.every((chapter) => _selected.contains(chapter.id));
  }

  int get _chapterCount => _allChapters.length;

  void _toggleVolume(Volume volume, {required bool select}) {
    final ids = volume.chapters.map((chapter) => chapter.id);
    setState(() {
      if (select) {
        _selected.addAll(ids);
      } else {
        _selected.removeAll(ids);
      }
    });
  }

  /// 卷名：勾选框选整卷，点其它位置收起或展开。
  Widget _volumeRow(BuildContext context, int index) {
    final theme = Theme.of(context);
    final volume = _volumes[index];
    final total = volume.chapters.length;
    final selected = volume.chapters
        .where((chapter) => _selected.contains(chapter.id))
        .length;
    final expanded = !_collapsed.contains(index);
    return Semantics(
      expanded: expanded,
      child: ListTile(
        dense: true,
        tileColor: theme.colorScheme.surfaceContainerLowest,
        leading: Checkbox(
          tristate: true,
          value: selected == 0
              ? false
              : selected == total
                  ? true
                  : null,
          onChanged: total == 0
              ? null
              : (_) => _toggleVolume(volume, select: selected < total),
        ),
        title: Text(
          volume.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$selected/$total', style: theme.textTheme.bodySmall),
            const SizedBox(width: 8),
            Icon(
              expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            ),
          ],
        ),
        onTap: () => setState(() {
          if (!_collapsed.remove(index)) {
            _collapsed.add(index);
          }
        }),
      ),
    );
  }

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(_allChapters.map((chapter) => chapter.id));
      }
    });
  }

  void _confirm() {
    if (_selected.isEmpty) {
      return;
    }
    Navigator.of(context).pop(
      DownloadChapterSelection(
        chapterIds: Set<int>.from(_selected),
        includeImages: _includeImages,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _rows();
    final downloaded =
        _manager.taskForNovel(widget.novelId)?.completedChapterIds ??
            const <int>{};
    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '下载章节',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: _toggleAll,
                    child: Text(_allSelected ? '取消全选' : '全选'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    '已选 ${_selected.length}/$_chapterCount 章',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  const Text('下载内容：'),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('文字+图'),
                    selected: _includeImages,
                    onSelected: (_) {
                      setState(() => _includeImages = true);
                    },
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('仅文字'),
                    selected: !_includeImages,
                    onSelected: (_) {
                      setState(() => _includeImages = false);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Divider(height: 1),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('没有可下载的章节'))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        final chapter = row.chapter;
                        if (chapter == null) {
                          return _volumeRow(context, row.volume);
                        }
                        return CheckboxListTile(
                          contentPadding:
                              const EdgeInsets.only(left: 32, right: 16),
                          value: _selected.contains(chapter.id),
                          onChanged: (value) {
                            setState(() {
                              if (value ?? false) {
                                _selected.add(chapter.id);
                              } else {
                                _selected.remove(chapter.id);
                              }
                            });
                          },
                          title: Text(
                            chapter.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          secondary: downloaded.contains(chapter.id)
                              ? Text(
                                  context.localizations().chapterDownloaded,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                )
                              : null,
                          controlAffinity: ListTileControlAffinity.leading,
                          dense: true,
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _selected.isEmpty ? null : _confirm,
                      child: const Text('开始下载'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
