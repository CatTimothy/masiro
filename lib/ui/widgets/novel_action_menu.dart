import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/collection_store.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/haptic.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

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
  // 长按菜单必须立即出现；收藏状态在菜单打开后异步补齐，不能等全量收藏刷新。
  unawaited(collection.ensureLoaded());
  if (showDebugTools && getIt.isRegistered<Logger>()) {
    getIt<Logger>().i(
      'novel-action-menu: open known=${collection.isLoaded} '
      'options=favorite,block',
    );
  }
  final action = await showModalBottomSheet<_NovelAction>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return AnimatedBuilder(
        animation: collection,
        builder: (context, _) {
          final known = collection.isLoaded;
          final collected = known && collection.contains(novelId);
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
                if (!known)
                  ListTile(
                    leading: SizedBox(
                      width: 24,
                      height: 24,
                      child: collection.isLoading
                          ? const AppLoadingIndicator(strokeWidth: 2)
                          : const Icon(Icons.error_outline_rounded),
                    ),
                    title: Text(
                      collection.isLoading ? '读取收藏状态…' : '读取收藏状态失败',
                    ),
                    enabled: false,
                  )
                else
                  ListTile(
                    leading: Icon(
                      collected
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                    ),
                    title: Text(collected ? '取消收藏' : '收藏'),
                    onTap: () => Navigator.of(
                      sheetContext,
                    ).pop(_NovelAction.favorite),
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
    },
  );
  if (action == null || !context.mounted) {
    return;
  }
  switch (action) {
    case _NovelAction.favorite:
      final wasCollected = collection.contains(novelId);
      final ok = await collection.toggle(novelId);
      if (!context.mounted) {
        return;
      }
      (ok ? (wasCollected ? '已取消收藏' : '已收藏') : '操作失败').toast();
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
        '屏蔽失败'.toast();
        return;
      }
      HomeWidgetService.instance.scheduleUpdate();
      await showUndoToast(
        message: '已屏蔽《$title》',
        onUndo: () async {
          await NovelBlacklistStore.instance.unblock(novelId);
          HomeWidgetService.instance.scheduleUpdate();
        },
      );
  }
}

enum _NovelAction { favorite, block }
