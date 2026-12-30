import 'package:flutter/material.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/post_collection_cache.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/haptic.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 论坛卡片长按菜单：收藏/取消收藏论坛。
Future<void> showForumActionMenu(
  BuildContext context, {
  required int forumId,
  required String title,
}) async {
  if (forumId <= 0) {
    return;
  }
  triggerLongPressHaptic();
  final repository = getIt<MasiroRepository>();
  // 先立即弹菜单，再在菜单内部异步读取论坛关注状态；不要等网络请求结束才显示弹窗。
  final detailFuture = repository.getForumDetail(forumId);
  final action = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return FutureBuilder<ForumDetail>(
        future: detailFuture,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState != ConnectionState.done;
          final detail = snapshot.data;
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
                if (loading)
                  const ListTile(
                    leading: SizedBox(
                      width: 24,
                      height: 24,
                      child: AppLoadingIndicator(strokeWidth: 2),
                    ),
                    title: Text('读取论坛状态…'),
                    enabled: false,
                  )
                else if (detail == null)
                  const ListTile(
                    leading: Icon(Icons.error_outline_rounded),
                    title: Text('加载论坛信息失败'),
                    enabled: false,
                  )
                else
                  ListTile(
                    leading: Icon(
                      detail.followed
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                    ),
                    title: Text(detail.followed ? '取消收藏' : '收藏'),
                    onTap: () => Navigator.of(sheetContext).pop(true),
                  ),
              ],
            ),
          );
        },
      );
    },
  );
  if (action != true || !context.mounted) {
    return;
  }
  final ForumDetail detail;
  try {
    detail = await detailFuture;
  } catch (_) {
    if (context.mounted) {
      '加载论坛信息失败'.toast();
    }
    return;
  }
  if (!context.mounted) {
    return;
  }
  final followed = detail.followed;
  final csrfToken = detail.csrfToken;
  final next = !followed;
  final result = await repository.setForumFollow(
    forumId: forumId,
    follow: next,
    csrfToken: csrfToken,
  );
  if (!context.mounted) {
    return;
  }
  if (!result.ok) {
    (result.msg ?? '操作失败').toast();
    return;
  }
  (next ? '已收藏' : '已取消收藏').toast();
  await invalidateForumCollectionCache();
}
