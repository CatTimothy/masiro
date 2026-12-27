import 'package:flutter/material.dart';
import 'package:masiro/data/repository/collection_store.dart';
import 'package:masiro/misc/haptic.dart';
import 'package:masiro/misc/toast.dart';

/// 小说卡片长按菜单：收藏。
Future<void> showNovelActionMenu(
  BuildContext context, {
  required int novelId,
  required String title,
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
      (ok ? (collected ? '已取消收藏' : '已收藏') : '操作失败').toast();
  }
}

enum _NovelAction { favorite }
