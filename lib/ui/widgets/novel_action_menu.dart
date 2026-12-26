import 'dart:async';

import 'package:flutter/material.dart';
import 'package:masiro/data/repository/collection_store.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/misc/haptic.dart';

/// 小说卡片长按菜单：收藏 / 屏蔽。
Future<void> showNovelActionMenu(
  BuildContext context, {
  required int novelId,
  required String title,
  String coverUrl = '',
  String author = '',
}) async {
  if (novelId <= 0) {
    return;
  }
  triggerLongPressHaptic();
  final collection = CollectionStore.instance;
  await collection.ensureLoaded();
  if (!context.mounted) {
    return;
  }
  final collected = collection.contains(novelId);
  final action = await showModalBottomSheet<_NovelAction>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                '《$title》',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: Icon(
                collected
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
              ),
              title: Text(collected ? '取消收藏' : '收藏'),
              onTap: () => Navigator.of(sheetContext).pop(_NovelAction.favorite),
            ),
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: const Text('屏蔽这本小说'),
              onTap: () => Navigator.of(sheetContext).pop(_NovelAction.block),
            ),
          ],
        ),
      );
    },
  );
  if (action == null || !context.mounted) {
    return;
  }
  switch (action) {
    case _NovelAction.favorite:
      final ok = await collection.toggle(novelId);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ok ? (collected ? '已取消收藏' : '已收藏') : '操作失败')),
      );
    case _NovelAction.block:
      final ok = await NovelBlacklistStore.instance.block(
        novelId: novelId,
        title: title,
        coverUrl: coverUrl,
        author: author,
      );
      if (!context.mounted) {
        return;
      }
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('屏蔽失败')),
        );
        return;
      }
      HomeWidgetService.instance.scheduleUpdate();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已屏蔽《$title》'),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () {
              unawaited(
                NovelBlacklistStore.instance.unblock(novelId).then((_) {
                  HomeWidgetService.instance.scheduleUpdate();
                }),
              );
            },
          ),
        ),
      );
  }
}

enum _NovelAction { favorite, block }
