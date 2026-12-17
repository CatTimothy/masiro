import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

/// 本地阅读历史：只记录打开过的作品，便于快速回到详情页。
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _prefs = PreferencesRepository();
  late List<Map<String, dynamic>> _items;

  @override
  void initState() {
    super.initState();
    _items = _prefs.readingHistory;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(
        title: Text(localizations.history),
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              tooltip: localizations.clearHistory,
              onPressed: () async {
                await _prefs.clearReadingHistory();
                if (mounted) {
                  setState(() => _items = const []);
                }
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: _items.isEmpty
          ? Center(child: Text(localizations.noContentMessage))
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: _items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = _items[index];
                final rawNovelId = item['novelId'];
                final itemNovelId = rawNovelId is int
                    ? rawNovelId
                    : int.tryParse('$rawNovelId');
                return Dismissible(
                  key: ValueKey('history-${itemNovelId ?? index}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Icon(
                      Icons.delete_outline_rounded,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                  onDismissed: (_) async {
                    if (itemNovelId != null) {
                      await _prefs.removeReadingHistory(itemNovelId);
                    }
                    if (mounted) {
                      setState(() {
                        _items = List<Map<String, dynamic>>.from(_items)
                          ..removeWhere((e) => e['novelId'] == item['novelId']);
                      });
                    }
                  },
                  child: Card(
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: CachedImage(
                        url: item['coverUrl'] as String? ?? '',
                        width: 42,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    ),
                    title: Text(
                      item['title'] as String? ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: localizations.clearHistory,
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () async {
                            if (itemNovelId != null) {
                              await _prefs.removeReadingHistory(itemNovelId);
                            }
                            if (!mounted) {
                              return;
                            }
                            setState(() {
                              _items =
                                  List<Map<String, dynamic>>.from(_items)
                                    ..removeWhere(
                                      (e) => e['novelId'] == item['novelId'],
                                    );
                            });
                          },
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () {
                      // 历史里的 novelId 来自 JSON，可能是 int 也可能被序列化成字符串，
                      // 统一转成 int，避免详情页拿到非法 id 后渲染空白。
                      final rawId = item['novelId'];
                      final novelId = rawId is int
                          ? rawId
                          : int.tryParse('$rawId');
                      if (novelId == null) {
                        context.localizations().errorUnknown.toast();
                        return;
                      }
                      context.push(
                        RoutePath.novel,
                        extra: {'novelId': novelId},
                      );
                    },
                  ),
                ),
                );
              },
            ),
    );
  }
}
