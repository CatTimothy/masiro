import 'package:flutter/material.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/post_collection_cache.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/haptic.dart';
import 'package:masiro/misc/toast.dart';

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
  final bool followed;
  final String csrfToken;
  try {
    final detail = await repository.getForumDetail(forumId);
    followed = detail.followed;
    csrfToken = detail.csrfToken;
  } catch (_) {
    if (context.mounted) {
      '加载论坛信息失败'.toast();
    }
    return;
  }
  if (!context.mounted) {
    return;
  }

  final action = await showModalBottomSheet<bool>(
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
                followed
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
              ),
              title: Text(followed ? '取消收藏' : '收藏'),
              onTap: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
        ),
      );
    },
  );
  if (action != true || !context.mounted) {
    return;
  }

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
