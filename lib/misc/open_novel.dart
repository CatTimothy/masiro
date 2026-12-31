import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/router.dart';

/// 打开收藏的小说：读过的直接回到上次读到的章节，没读过的进详情页。
///
/// 章节内的具体位置由阅读页自己恢复；详情页可从阅读页右上角进入。
/// 在详情页改过收藏状态时返回 true。
Future<bool> openFavoriteNovel(BuildContext context, Novel novel) async {
  final user = await getIt<UserRepository>().getCurrentUser();
  final chapterId = PreferencesRepository().lastReadChapterForNovel(
    user?.userId ?? defaultUserId,
    novel.id,
  );
  if (!context.mounted) {
    return false;
  }
  if (chapterId == null) {
    final changed = await context.push<Object?>(
      RoutePath.novel,
      extra: {'novelId': novel.id},
    );
    return changed == true;
  }
  await context.push<Object?>(
    RoutePath.reader,
    extra: {
      'novelId': novel.id,
      'chapterId': chapterId,
      'novelTitle': novel.title,
      'coverUrl': novel.coverImg,
    },
  );
  return false;
}
