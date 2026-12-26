import 'dart:async';

import 'package:flutter/material.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

/// 屏蔽列表：单条取消、管理多选取消。
class BlockedNovelsScreen extends StatefulWidget {
  const BlockedNovelsScreen({super.key});

  @override
  State<BlockedNovelsScreen> createState() => _BlockedNovelsScreenState();
}

class _BlockedNovelsScreenState extends State<BlockedNovelsScreen> {
  final _store = NovelBlacklistStore.instance;
  final Set<int> _selected = <int>{};
  bool _managing = false;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onChanged);
    unawaited(_store.ensureLoaded());
  }

  @override
  void dispose() {
    _store.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) {
      return;
    }
    final ids = _store.entries.map((entry) => entry.novelId).toSet();
    _selected.removeWhere((id) => !ids.contains(id));
    setState(() {});
  }

  void _toggleManaging() {
    setState(() {
      _managing = !_managing;
      if (!_managing) {
        _selected.clear();
      }
    });
  }

  void _toggleSelected(int id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
  }

  Future<void> _unblockSingle(NovelBlacklistEntry entry) async {
    final removed = await _store.unblockMany([entry.novelId]);
    if (!mounted || removed.isEmpty) {
      return;
    }
    HomeWidgetService.instance.scheduleUpdate();
    _showUndo(removed);
  }

  Future<void> _unblockSelected() async {
    if (_selected.isEmpty) {
      return;
    }
    final removed = await _store.unblockMany(_selected.toList());
    if (!mounted) {
      return;
    }
    setState(() {
      _selected.clear();
      _managing = false;
    });
    if (removed.isNotEmpty) {
      HomeWidgetService.instance.scheduleUpdate();
      _showUndo(removed);
    }
  }

  void _showUndo(List<NovelBlacklistEntry> removed) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已取消屏蔽 ${removed.length} 本小说'),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () {
            unawaited(
              _store.restore(removed).then((_) {
                HomeWidgetService.instance.scheduleUpdate();
              }),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = _store.entries;
    final allSelected =
        entries.isNotEmpty && entries.every((entry) => _selected.contains(entry.novelId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('屏蔽列表'),
        actions: [
          if (entries.isNotEmpty)
            TextButton(
              onPressed: _toggleManaging,
              child: Text(_managing ? '完成' : '管理'),
            ),
        ],
      ),
      body: entries.isEmpty
          ? const Center(child: Text('还没有屏蔽任何小说'))
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final entry = entries[index];
                final selected = _selected.contains(entry.novelId);
                return Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: _managing
                        ? Checkbox(
                            value: selected,
                            onChanged: (_) => _toggleSelected(entry.novelId),
                          )
                        : _cover(entry),
                    title: Text(entry.title),
                    subtitle: Text(
                      entry.author.isEmpty ? '未知作者' : entry.author,
                    ),
                    trailing: _managing
                        ? null
                        : IconButton(
                            tooltip: '取消屏蔽',
                            onPressed: () => _unblockSingle(entry),
                            icon: const Icon(Icons.close_rounded),
                          ),
                    onTap: _managing
                        ? () => _toggleSelected(entry.novelId)
                        : null,
                    onLongPress: () {
                      if (!_managing) {
                        setState(() {
                          _managing = true;
                          _selected.add(entry.novelId);
                        });
                      }
                    },
                  ),
                );
              },
            ),
      bottomNavigationBar: _managing
          ? BottomAppBar(
              child: Row(
                children: [
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (allSelected) {
                          _selected.clear();
                        } else {
                          _selected
                            ..clear()
                            ..addAll(entries.map((entry) => entry.novelId));
                        }
                      });
                    },
                    child: Text(allSelected ? '取消全选' : '全选'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: _selected.isEmpty ? null : _unblockSelected,
                      child: Text('取消屏蔽（${_selected.length}）'),
                    ),
                  ),
                ],
              ),
            )
          : null,
    );
  }

  Widget _cover(NovelBlacklistEntry entry) {
    final url = entry.coverUrl;
    return SizedBox(
      width: 44,
      height: 58,
      child: url.isEmpty
          ? const ColoredBox(
              color: Colors.black12,
              child: Icon(Icons.book_outlined),
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: CachedImage(url: url.toUrl(), fit: BoxFit.cover),
            ),
    );
  }
}
