import 'package:masiro/data/network/forum_parser.dart';

/// 去掉重复的页和重复的论坛。
///
/// 并发加载时同一页可能被追加两次；缓存里也可能残留历史重复页。
List<ForumListPage> dedupeForumListPages(List<ForumListPage> pages) {
  final sorted = [...pages]..sort((a, b) => a.page.compareTo(b.page));
  final seenPages = <int>{};
  final seenForums = <int>{};
  final result = <ForumListPage>[];
  for (final page in sorted) {
    if (!seenPages.add(page.page)) {
      continue;
    }
    final forums = <ForumListItem>[];
    for (final forum in page.forums) {
      if (seenForums.add(forum.id)) {
        forums.add(forum);
      }
    }
    result.add(
      ForumListPage(
        forums: forums,
        page: page.page,
        totalPages: page.totalPages,
      ),
    );
  }
  return result;
}

/// 合并多页；按页去重、按论坛 ID 去重，避免同一论坛出现两次。
ForumListPage mergeForumListPages(List<ForumListPage> pages) {
  final deduped = dedupeForumListPages(pages);
  if (deduped.isEmpty) {
    return const ForumListPage(forums: [], page: 1, totalPages: 1);
  }
  final last = deduped.last;
  return ForumListPage(
    forums: [for (final page in deduped) ...page.forums],
    page: last.page,
    totalPages: last.totalPages,
  );
}
