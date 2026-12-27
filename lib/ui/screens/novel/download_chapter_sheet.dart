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
  late final List<_DownloadNode> _nodes;
  final _manager = OfflineDownloadManager.instance;
  final Set<int> _selected = <int>{};
  bool _includeImages = true;

  @override
  void initState() {
    super.initState();
    final nodes = <_DownloadNode>[];
    for (final volume in widget.novel.volumes) {
      nodes.add(_DownloadNode.volume(volume));
      for (final chapter in volume.chapters) {
        nodes.add(_DownloadNode.chapter(chapter));
      }
    }
    _nodes = nodes;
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

  Iterable<Chapter> get _allChapters =>
      _nodes.where((node) => node.chapter != null).map((node) => node.chapter!);

  bool get _allSelected {
    final all = _allChapters;
    return all.isNotEmpty && all.every((chapter) => _selected.contains(chapter.id));
  }

  int get _chapterCount => _nodes.where((node) => node.chapter != null).length;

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
              child: _nodes.isEmpty
                  ? const Center(child: Text('没有可下载的章节'))
                  : ListView.builder(
                      itemCount: _nodes.length,
                      itemBuilder: (context, index) {
                        final node = _nodes[index];
                        final chapter = node.chapter;
                        if (chapter == null) {
                          return Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            color: theme.colorScheme.surfaceContainerLowest,
                            child: Text(
                              node.volume?.title ?? '',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        }
                        return CheckboxListTile(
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

class _DownloadNode {
  final Volume? volume;
  final Chapter? chapter;

  const _DownloadNode.volume(this.volume) : chapter = null;
  const _DownloadNode.chapter(this.chapter) : volume = null;
}
