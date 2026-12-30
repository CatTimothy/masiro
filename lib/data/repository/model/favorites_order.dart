import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';

/// 小说收藏的排序方式。
enum FavoritesSort {
  /// 最近阅读的在前，没读过的按站点顺序排在后面。
  recentRead,

  /// 最近更新的在前。
  updated,

  /// 按书名。
  title,

  /// 收藏数多的在前。
  collections,

  /// 字数多的在前。
  words,

  /// 站点返回的收藏顺序。
  site;

  static FavoritesSort fromName(String? name) => values.firstWhere(
        (value) => value.name == name,
        orElse: () => FavoritesSort.recentRead,
      );
}

/// 小说收藏的筛选方式（以本机阅读记录为准）。
enum FavoritesFilter {
  all,
  read,
  unread;

  static FavoritesFilter fromName(String? name) => values.firstWhere(
        (value) => value.name == name,
        orElse: () => FavoritesFilter.all,
      );

  /// 对应筛选面板里的已读条件。
  static FavoritesFilter fromRead(bool? read) => switch (read) {
        null => all,
        true => FavoritesFilter.read,
        false => unread,
      };

  bool? get asRead => switch (this) {
        all => null,
        FavoritesFilter.read => true,
        unread => false,
      };
}

/// 小说收藏的显示方式。
enum FavoritesView {
  /// 封面 + 标题 + 作者 + 更新信息的卡片。
  card,

  /// 不带封面的紧凑列表，一屏能看到更多作品。
  list,

  /// 只有封面和书名的网格。
  grid;

  static FavoritesView fromName(String? name) => values.firstWhere(
        (value) => value.name == name,
        orElse: () => FavoritesView.card,
      );
}

/// 在本机按筛选面板的条件过滤收藏；规则与站点一致，多个标签要同时具备。
///
/// 排序与已读状态由 [arrangeFavorites] 处理。
List<Novel> filterFavorites(List<Novel> novels, NovelFilter filter) => [
      for (final novel in novels)
        if ((filter.original == null || novel.isOriginal == filter.original) &&
            (filter.status == null || novel.status == filter.status) &&
            (filter.tags.isEmpty ||
                novel.tagsById.keys.toSet().containsAll(filter.tags)))
          novel,
    ];

/// 按 [sort] / [filter] 整理收藏列表；[readAt] 是作品 id → 最近阅读时间。
List<Novel> arrangeFavorites(
  List<Novel> novels, {
  required Map<int, DateTime> readAt,
  FavoritesSort sort = FavoritesSort.recentRead,
  FavoritesFilter filter = FavoritesFilter.all,
}) {
  final indexed = [
    for (final (index, novel) in novels.indexed)
      if (switch (filter) {
        FavoritesFilter.all => true,
        FavoritesFilter.read => readAt.containsKey(novel.id),
        FavoritesFilter.unread => !readAt.containsKey(novel.id),
      })
        (index, novel),
  ];
  // 没有值的排在后面；List.sort 不稳定，相同时用原下标保持站点顺序。
  int newestFirst<T extends Comparable<Object>>(T? a, T? b) {
    if (a == null || b == null) {
      return a == b ? 0 : (a == null ? 1 : -1);
    }
    return b.compareTo(a);
  }

  indexed.sort((a, b) {
    final order = switch (sort) {
      FavoritesSort.recentRead =>
        newestFirst<DateTime>(readAt[a.$2.id], readAt[b.$2.id]),
      FavoritesSort.updated => newestFirst<String>(
          _emptyToNull(a.$2.lastUpdatedTime),
          _emptyToNull(b.$2.lastUpdatedTime),
        ),
      FavoritesSort.title => a.$2.title.compareTo(b.$2.title),
      FavoritesSort.collections =>
        b.$2.collections.compareTo(a.$2.collections),
      FavoritesSort.words => b.$2.words.compareTo(a.$2.words),
      FavoritesSort.site => 0,
    };
    return order != 0 ? order : a.$1.compareTo(b.$1);
  });
  return [for (final (_, novel) in indexed) novel];
}

String? _emptyToNull(String? value) =>
    value == null || value.trim().isEmpty ? null : value.trim();
